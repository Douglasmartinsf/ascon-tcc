`timescale 1ns/1ps
// Medição de latência do topo público `ascon_aead128` (caixa-preta).
// Produtor sem pausas: en_reg_ascon_i = 1 e cada item (init, transferências
// AD/PT, finalização) é apresentado na descida seguinte à aceitação do item
// anterior e mantido até valid/ready. Tag de 16 bytes (tag_truncate_i = 0).
// Latência: da borda em que init_i e init_ready_o estão ativos até a primeira
// borda com end_tag_o ativo. Fases, por bordas de subida:
//   init = end_initialisation_o - aceitação de init
//   ad   = end_associate_o - end_initialisation_o
//   pt   = end_cipher_o - end_associate_o (inclui o padding final de PT)
//   fin  = end_tag_o - end_cipher_o
// Os estímulos e as saídas esperadas vêm de sim/tools/latency_reference.c.
module ascon_aead128_latency_tb;
  localparam time CLK_HALF_PERIOD = 50ns;
  localparam int MAX_TRANSFERS = 17;
  localparam int CASE_TIMEOUT = 2000;

  logic clock_s = 0, reset_s = 1, enable_s = 1, init_s = 0, associate_s = 0;
  logic valid_s = 0, last_s = 0, final_s = 0;
  logic [127:0] key_s = 0, nonce_s = 0, data_s = 0, cipher_s, tag_s;
  logic [4:0] bytes_s = 0, cipher_bytes_s, tag_bytes_s;
  logic init_ready_s, ready_s, final_ready_s, busy_s;
  logic init_done_s, block_done_s, ad_done_s, pt_done_s, tag_done_s, cipher_valid_s;

  always #CLK_HALF_PERIOD clock_s = ~clock_s;

  ascon_aead128 dut (
    .clock_i(clock_s), .resetb_i(reset_s), .init_i(init_s), .en_reg_ascon_i(enable_s),
    .associate_data_i(associate_s), .finalisation_i(final_s), .key_i(key_s), .nonce_i(nonce_s),
    .data_i(data_s), .data_valid_i(valid_s), .data_bytes_i(bytes_s), .data_last_i(last_s),
    .tag_truncate_i(1'b0), .tag_bytes_i(5'd16), .tag_bytes_o(tag_bytes_s),
    .init_ready_o(init_ready_s), .data_ready_o(ready_s), .finalisation_ready_o(final_ready_s),
    .busy_o(busy_s), .end_initialisation_o(init_done_s), .block_done_o(block_done_s),
    .end_associate_o(ad_done_s), .end_cipher_o(pt_done_s), .cipher_o(cipher_s),
    .cipher_bytes_o(cipher_bytes_s), .cipher_valid_o(cipher_valid_s), .tag_o(tag_s),
    .end_tag_o(tag_done_s)
  );

  int cases_s = 0, tags_s = 0, cipher_blocks_s = 0, transfers_s = 0;
  int contract_errors_s = 0, gap_errors_s = 0;

  // Latências contratuais da aceitação até o pulso, sem pausas
  // (etapa-3-controlador.md, etapa-4-ad.md, etapa-5-pt.md, etapa-5-finalizacao.md).
  function automatic int expected_latency(input bit ad, input int bytes, input bit last);
    if (ad) return bytes == 0 ? 1 : !last ? 12 : bytes == 16 ? 25 : 13;
    return bytes < 16 ? 1 : last ? 13 : 12;
  endfunction

  task automatic reset_dut;
    @(negedge clock_s);
    reset_s = 1; init_s = 0; valid_s = 0; final_s = 0; enable_s = 1;
    repeat (3) @(posedge clock_s);
    @(negedge clock_s);
    reset_s = 0;
    repeat (2) @(posedge clock_s);
  endtask

  task automatic run_case(input int fd, input int out_fd, input int actual_fd);
    int id, alen, plen, ad_n, pt_n, n_items, item, cipher_index, done_index;
    logic [127:0] key_value, nonce_value, expected_tag;
    logic [127:0] values[2*MAX_TRANSFERS], expected_cipher[MAX_TRANSFERS];
    int counts[2*MAX_TRANSFERS], lasts[2*MAX_TRANSFERS], cipher_counts[MAX_TRANSFERS];
    longint edge_index, accept_edge[2*MAX_TRANSFERS+2], t_init, t_ad, t_pt, t_tag;
    int init_seen, ad_seen, pt_seen, tag_seen;
    bit accept;
    string actual_line;

    if ($fscanf(fd, "%d %d %d %d %d\n", id, alen, plen, ad_n, pt_n) != 5 || id != cases_s ||
        ad_n != (alen == 0 ? 1 : (alen + 15) / 16) || pt_n != (plen == 0 ? 1 : (plen + 15) / 16) ||
        ad_n > MAX_TRANSFERS || pt_n > MAX_TRANSFERS)
      $fatal(1, "Malformed latency vector header at case %0d", cases_s);
    if ($fscanf(fd, "%h %h\n", key_value, nonce_value) != 2) $fatal(1, "Key/nonce missing");
    cipher_index = 0;
    for (int i = 0; i < ad_n + pt_n; i++) begin
      if ($fscanf(fd, "%d %d %h\n", counts[i], lasts[i], values[i]) != 3 ||
          lasts[i] != ((i == ad_n - 1) || (i == ad_n + pt_n - 1)))
        $fatal(1, "Malformed transfer %0d of case %0d", i, id);
      if (i >= ad_n) begin
        if ($fscanf(fd, "%h\n", expected_cipher[i - ad_n]) != 1) $fatal(1, "Expected cipher missing");
        cipher_counts[i - ad_n] = counts[i];
      end
    end
    if ($fscanf(fd, "%h\n", expected_tag) != 1) $fatal(1, "Expected tag missing");

    reset_dut();
    // Itens: 0 = init; 1..ad_n = AD; ad_n+1..ad_n+pt_n = PT; último = finalização.
    n_items = ad_n + pt_n + 2;
    item = 0; edge_index = 0; cipher_index = 0; done_index = 0;
    t_init = -1; t_ad = -1; t_pt = -1; t_tag = -1;
    init_seen = 0; ad_seen = 0; pt_seen = 0; tag_seen = 0;
    actual_line = "";
    while (tag_seen == 0) begin
      @(negedge clock_s);
      enable_s = 1;
      init_s = 0; valid_s = 0; final_s = 0;
      if (item == 0) begin
        init_s = 1; key_s = key_value; nonce_s = nonce_value;
      end else if (item <= ad_n + pt_n) begin
        valid_s = 1; associate_s = (item <= ad_n);
        data_s = values[item - 1]; bytes_s = 5'(counts[item - 1]); last_s = lasts[item - 1];
      end else if (item == n_items - 1) begin
        final_s = 1;
      end
      #1;
      accept = (item == 0) ? (init_s && init_ready_s) :
               (item <= ad_n + pt_n) ? (valid_s && ready_s) :
               (item == n_items - 1) ? (final_s && final_ready_s) : 1'b0;
      @(posedge clock_s);
      #1;
      if (item > 0) edge_index++;
      if (accept) begin
        accept_edge[item] = edge_index;
        // Sem bolhas: cada item é aceito na borda seguinte à conclusão anterior.
        if (item == 1 && edge_index != t_init + 1) gap_errors_s++;
        if (item > 1 && item < n_items - 1 && edge_index != accept_edge[item - 1] +
            expected_latency(item - 1 <= ad_n, counts[item - 2], lasts[item - 2]) + 1)
          gap_errors_s++;
        if (item == n_items - 1 && edge_index != t_pt + 1) gap_errors_s++;
        item++;
      end
      // Monitores (E0 = aceitação de init).
      if (init_done_s) begin
        init_seen++; t_init = edge_index;
        if (edge_index != 15) contract_errors_s++;
      end
      if (block_done_s) begin
        int idx;
        idx = done_index + 1;
        if (idx > ad_n + pt_n ||
            edge_index - accept_edge[idx] != expected_latency(idx <= ad_n, counts[idx - 1], lasts[idx - 1]))
          contract_errors_s++;
        done_index++; transfers_s++;
      end
      if (ad_done_s) begin ad_seen++; t_ad = edge_index; end
      if (pt_done_s) begin pt_seen++; t_pt = edge_index; end
      if (cipher_valid_s) begin
        if (cipher_index >= pt_n || cipher_counts[cipher_index] == 0 ||
            cipher_s !== expected_cipher[cipher_index] ||
            cipher_bytes_s !== 5'(cipher_counts[cipher_index]))
          $fatal(1, "Ciphertext mismatch case=%0d fragment=%0d received=%032h expected=%032h",
                 id, cipher_index, cipher_s, expected_cipher[cipher_index]);
        for (int b = 0; b < cipher_counts[cipher_index]; b++)
          actual_line = {actual_line, $sformatf("%02h", cipher_s[8*b +: 8])};
        cipher_index++; cipher_blocks_s++;
        // Transferências PT vazias não emitem ciphertext.
        while (cipher_index < pt_n && cipher_counts[cipher_index] == 0) cipher_index++;
      end
      if (tag_done_s) begin
        tag_seen++; t_tag = edge_index;
        if (tag_s !== expected_tag || tag_bytes_s !== 5'd16)
          $fatal(1, "Tag mismatch case=%0d received=%032h expected=%032h", id, tag_s, expected_tag);
        for (int b = 0; b < 16; b++) actual_line = {actual_line, $sformatf("%02h", tag_s[8*b +: 8])};
        if (edge_index - accept_edge[n_items - 1] != 17) contract_errors_s++;
        tags_s++;
      end
      if (edge_index > CASE_TIMEOUT) $fatal(1, "Latency case %0d timeout", id);
    end
    // Desativa as entradas; os pulsos devem ter sido únicos.
    @(negedge clock_s);
    init_s = 0; valid_s = 0; final_s = 0;
    if (init_seen != 1 || ad_seen != 1 || pt_seen != 1 || tag_seen != 1 ||
        done_index != ad_n + pt_n || item != n_items ||
        cipher_index != pt_n && !(plen == 0 && cipher_index == 0) ||
        !(t_init < t_ad && t_ad < t_pt && t_pt < t_tag))
      $fatal(1, "Latency protocol mismatch case=%0d", id);
    // id ad_bytes pt_bytes ad_transf pt_transf total init ad pt fin
    $fdisplay(out_fd, "%0d %0d %0d %0d %0d %0d %0d %0d %0d %0d", id, alen, plen, ad_n, pt_n,
              t_tag, t_init, t_ad - t_init, t_pt - t_ad, t_tag - t_pt);
    $fdisplay(actual_fd, "%0d %0d %0d %s", id, alen, plen + 16, actual_line);
    cases_s++;
  endtask

  initial begin
    string stim_name, out_name, actual_name, label;
    int fd, out_fd, actual_fd, total;
    if (!$value$plusargs("STIM=%s", stim_name)) stim_name = "latency_aead128_stim.txt";
    if (!$value$plusargs("OUT=%s", out_name)) out_name = "latency_aead128.txt";
    if (!$value$plusargs("ACTUAL=%s", actual_name)) actual_name = "latency_aead128_actual.txt";
    if (!$value$plusargs("LABEL=%s", label)) label = "LAT_AEAD128";
    fd = $fopen(stim_name, "r");
    out_fd = $fopen(out_name, "w");
    actual_fd = $fopen(actual_name, "w");
    if (!fd || !out_fd || !actual_fd) $fatal(1, "Cannot open latency files");
    if ($fscanf(fd, "%d\n", total) != 1 || total <= 0) $fatal(1, "Malformed stimulus header");
    $fdisplay(out_fd, "# case ad_bytes pt_bytes ad_transfers pt_transfers total init ad pt fin");
    for (int sample = 0; sample < total; sample++) run_case(fd, out_fd, actual_fd);
    begin
      string trailing;
      if ($fscanf(fd, "%s", trailing) != -1) $fatal(1, "Extra latency vectors");
    end
    $fclose(fd); $fclose(out_fd); $fclose(actual_fd);
    $display("[%s] CASES: %0d", label, cases_s);
    $display("[%s] TAGS: %0d", label, tags_s);
    $display("[%s] TRANSFERS: %0d", label, transfers_s);
    $display("[%s] CIPHER_BLOCKS: %0d", label, cipher_blocks_s);
    $display("[%s] CONTRACT_ERRORS: %0d", label, contract_errors_s);
    $display("[%s] GAP_ERRORS: %0d", label, gap_errors_s);
    if (contract_errors_s != 0 || gap_errors_s != 0) $fatal(1, "Latency contract violated");
    $display("[%s] PASS", label);
    $finish;
  end
endmodule : ascon_aead128_latency_tb
