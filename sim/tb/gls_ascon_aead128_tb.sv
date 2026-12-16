`timescale 1ns / 1ps

// Carga da simulação com netlist (GLS) do ascon_aead128: os 800 vetores v1.2
// com os mesmos (AD, PT) sem padding, cifrados pela referência C
// (sim/tools/gls_reference.c, arquivo gls_aead128.txt). Tag completa de 16
// bytes, enable sempre ativo e nenhuma pausa: cada transferência é apresentada
// logo após a anterior ser aceita e o DUT a aceita quando ready sobe.
//
// Só portas públicas são usadas. Entradas mudam na descida ou, com
// GLS_STIMULUS_SDC, 1 ns após a subida. O handshake é amostrado 1 ns antes
// da subida e as saídas na descida.
module gls_ascon_aead128_tb;

`ifndef CLK_HALF_PERIOD
  `define CLK_HALF_PERIOD 50
`endif
  localparam realtime HALF_PERIOD = `CLK_HALF_PERIOD * 1ns;
  localparam int VECTOR_COUNT = `GLS_OPERATIONS;

  logic         clock_i = 1'b0;
  logic         resetb_i = 1'b1;
  logic         init_i = 1'b0;
  logic         en_reg_ascon_i = 1'b1;
  logic         associate_data_i = 1'b0;
  logic         finalisation_i = 1'b0;
  logic [127:0] key_i = '0;
  logic [127:0] nonce_i = '0;
  logic [127:0] data_i = '0;
  logic         data_valid_i = 1'b0;
  logic [4:0]   data_bytes_i = '0;
  logic         data_last_i = 1'b0;
  logic         tag_truncate_i = 1'b0;
  logic [4:0]   tag_bytes_i = 5'd16;

  logic         init_ready_o, data_ready_o, finalisation_ready_o, busy_o;
  logic         end_initialisation_o, block_done_o, end_associate_o, end_cipher_o;
  logic [127:0] cipher_o, tag_o;
  logic [4:0]   cipher_bytes_o, tag_bytes_o;
  logic         cipher_valid_o, end_tag_o;

  ascon_aead128 dut (
      .clock_i, .resetb_i, .init_i, .en_reg_ascon_i, .associate_data_i, .finalisation_i,
      .key_i, .nonce_i, .data_i, .data_valid_i, .data_bytes_i, .data_last_i,
      .tag_truncate_i, .tag_bytes_i, .init_ready_o, .data_ready_o, .finalisation_ready_o,
      .busy_o, .end_initialisation_o, .block_done_o, .end_associate_o, .end_cipher_o,
      .cipher_o, .cipher_bytes_o, .cipher_valid_o, .tag_o, .tag_bytes_o, .end_tag_o
  );

  always #HALF_PERIOD clock_i = ~clock_i;

  // Resultados esperados, na ordem em que o DUT deve publicá-los.
  logic [127:0] expected_cipher_q[$], expected_tag_q[$];
  int           expected_bytes_q[$];
  bit           checking = 1'b0;
  int cases = 0, tags = 0, cipher_blocks = 0, transfers = 0, inits = 0;
  int ad_ends = 0, pt_ends = 0, failures = 0, operations_ok = 0;
  int operation_failures = 0;

  task automatic fail(input string message);
    failures++;
    if (failures <= 10) $display("[GLS] FAIL: %s", message);
  endtask

  // Verificador das saídas: os pulsos de conclusão duram um ciclo e são
  // amostrados uma vez por borda de descida.
  always @(negedge clock_i) begin
    if (checking) begin
      if ($isunknown({end_initialisation_o, block_done_o, end_associate_o, end_cipher_o,
                      cipher_valid_o, end_tag_o, init_ready_o, data_ready_o,
                      finalisation_ready_o, busy_o}))
        fail($sformatf("unknown control output at %0t", $time));
      if (end_initialisation_o === 1'b1) inits++;
      if (block_done_o === 1'b1) transfers++;
      if (end_associate_o === 1'b1) ad_ends++;
      if (end_cipher_o === 1'b1) pt_ends++;
      if (cipher_valid_o === 1'b1) begin
        if (expected_cipher_q.size() == 0) begin
          fail("unexpected ciphertext");
        end else begin
          logic [127:0] expected;
          int bytes;
          expected = expected_cipher_q.pop_front();
          bytes = expected_bytes_q.pop_front();
          if (cipher_o !== expected || cipher_bytes_o !== 5'(bytes))
            fail($sformatf("ciphertext %032h/%0d, expected %032h/%0d",
                           cipher_o, cipher_bytes_o, expected, bytes));
          cipher_blocks++;
        end
      end
      if (end_tag_o === 1'b1) begin
        if (expected_tag_q.size() == 0) begin
          fail("unexpected tag");
        end else begin
          logic [127:0] expected;
          expected = expected_tag_q.pop_front();
          if (tag_o !== expected || tag_bytes_o !== 5'd16)
            fail($sformatf("tag %032h/%0d, expected %032h/16", tag_o, tag_bytes_o, expected));
          if (failures == operation_failures) operations_ok++;
          operation_failures = failures;
          tags++;
        end
      end
    end
  end

  // Mantém as entradas aplicadas até o DUT aceitá-las: o ready é amostrado
  // 1 ns antes da borda de subida e a função retorna no próximo instante
  // permitido para aplicar entradas.
  typedef enum {ACCEPT_INIT, ACCEPT_DATA, ACCEPT_FINAL} accept_t;
  task automatic next_drive();
`ifdef GLS_STIMULUS_SDC
    @(posedge clock_i);
    #1ns;
`else
    @(negedge clock_i);
`endif
  endtask

  task automatic wait_accept(input accept_t kind);
    bit accepted;
    int cycles;
    cycles = 0;
    do begin
`ifdef GLS_STIMULUS_SDC
      #(2 * HALF_PERIOD - 2ns);
`else
      #(HALF_PERIOD - 1ns);
`endif
      case (kind)
        ACCEPT_INIT:  accepted = init_ready_o === 1'b1;
        ACCEPT_DATA:  accepted = data_ready_o === 1'b1;
        ACCEPT_FINAL: accepted = finalisation_ready_o === 1'b1;
      endcase
      next_drive();
      if (++cycles > 1000) $fatal(1, "[GLS] handshake timeout");
    end while (!accepted);
  endtask

  task automatic reset_dut();
    repeat (3) @(posedge clock_i);
    @(negedge clock_i);
    resetb_i = 1'b0;
    repeat (2) @(posedge clock_i);
  endtask

  task automatic idle_inputs();
    init_i = 1'b0;
    data_valid_i = 1'b0;
    finalisation_i = 1'b0;
    associate_data_i = 1'b0;
    data_last_i = 1'b0;
  endtask

  task automatic run_vectors();
    int fd, total, sample, count, alen, plen, ad_count, pt_count, bytes, last;
    logic [127:0] key_value, nonce_value, value, expected;
    string trailing;
    fd = $fopen("gls_aead128.txt", "r");
    if (!fd || $fscanf(fd, "%d\n", total) != 1 || total != VECTOR_COUNT)
      $fatal(1, "[GLS] stimulus header");
    next_drive();
    for (int index = 0; index < total; index++) begin
`ifdef GLS_RESET_EACH
      if (index != 0) begin
        for (int cycle = 0; tags < index && cycle < 100; cycle++) next_drive();
        if (tags != index || expected_cipher_q.size() != 0 || expected_tag_q.size() != 0)
          $fatal(1, "[GLS] operation incomplete before reset");
        checking = 1'b0;
        resetb_i = 1'b1;
        reset_dut();
        checking = 1'b1;
        next_drive();
      end
`endif
      if ($fscanf(fd, "%d %d %d %d %d %d\n", sample, count, alen, plen, ad_count, pt_count) != 6 ||
          sample != index || ad_count != (alen == 0 ? 1 : (alen + 15) / 16) ||
          pt_count != (plen == 0 ? 1 : (plen + 15) / 16))
        $fatal(1, "[GLS] malformed vector %0d", index);
      if ($fscanf(fd, "%h %h\n", key_value, nonce_value) != 2)
        $fatal(1, "[GLS] key/nonce missing in vector %0d", index);
      idle_inputs();
      key_i = key_value;
      nonce_i = nonce_value;
      init_i = 1'b1;
      wait_accept(ACCEPT_INIT);
      init_i = 1'b0;
      for (int transfer = 0; transfer < ad_count; transfer++) begin
        if ($fscanf(fd, "%d %d %h\n", bytes, last, value) != 3 ||
            last != (transfer == ad_count - 1))
          $fatal(1, "[GLS] malformed AD transfer in vector %0d", index);
        data_i = value;
        data_bytes_i = 5'(bytes);
        data_last_i = last != 0;
        associate_data_i = 1'b1;
        data_valid_i = 1'b1;
        wait_accept(ACCEPT_DATA);
      end
      for (int transfer = 0; transfer < pt_count; transfer++) begin
        if ($fscanf(fd, "%d %d %h %h\n", bytes, last, value, expected) != 4 ||
            last != (transfer == pt_count - 1))
          $fatal(1, "[GLS] malformed PT transfer in vector %0d", index);
        data_i = value;
        data_bytes_i = 5'(bytes);
        data_last_i = last != 0;
        associate_data_i = 1'b0;
        data_valid_i = 1'b1;
        if (bytes != 0) begin
          expected_cipher_q.push_back(expected);
          expected_bytes_q.push_back(bytes);
        end
        wait_accept(ACCEPT_DATA);
      end
      if ($fscanf(fd, "%h\n", expected) != 1) $fatal(1, "[GLS] tag missing in vector %0d", index);
      data_valid_i = 1'b0;
      data_last_i = 1'b0;
      finalisation_i = 1'b1;
      expected_tag_q.push_back(expected);
      wait_accept(ACCEPT_FINAL);
      idle_inputs();
      cases++;
    end
    if ($fscanf(fd, "%s", trailing) != -1) $fatal(1, "[GLS] extra stimulus");
    $fclose(fd);
  endtask

  initial begin
    // Reset assíncrono ativo em nível alto no topo público.
    reset_dut();
    checking = 1'b1;
    run_vectors();
    for (int cycle = 0; tags < VECTOR_COUNT && cycle < 100; cycle++) next_drive();

    $display("[GLS] CASES: %0d", cases);
    $display("[GLS] INITS: %0d", inits);
    $display("[GLS] TRANSFERS: %0d", transfers);
    $display("[GLS] AD_ENDS: %0d", ad_ends);
    $display("[GLS] PT_ENDS: %0d", pt_ends);
    $display("[GLS] CIPHER_BLOCKS: %0d", cipher_blocks);
    $display("[GLS] TAGS: %0d", tags);
    $display("[GLS] FAILURES: %0d", failures);
    if (failures != 0 || tags != VECTOR_COUNT || expected_cipher_q.size() != 0 ||
        expected_tag_q.size() != 0)
      $fatal(1, "[GLS] ascon_aead128 netlist validation failed");
    $display("[GLS] PASS");
    $finish;
  end

  final $display("[GLS] OPERATIONS_OK: %0d", operations_ok);

  initial begin
    #1s;
    $fatal(1, "[GLS] timeout");
  end

endmodule : gls_ascon_aead128_tb
