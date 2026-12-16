`timescale 1ns / 1ps

// Medição de latência do núcleo legado `ascon` (v1.2) nos 800 vetores.
// Reproduz o protocolo de ascon_tb.sv (pulsos na descida, espera pelos
// sinais de fim e reset por vetor) e acrescenta somente monitores de ciclo.
// Latência: da borda em que a FSM aceita init_i (idle -> conf_init) até a
// primeira borda com end_tag_o ativo. Fases, por bordas de subida:
//   init = fim de inicialização - aceitação de init
//   ad   = última subida de end_associate_o - fim de inicialização
//   pt   = última subida de end_cipher_o - fim de AD (blocos PT anteriores ao último)
//   fin  = subida de end_tag_o - fim de PT (último bloco preenchido + tag)
// Com +EAGER_AD, cada bloco de AD seguinte ao primeiro é apresentado assim que
// a FSM pode aceitá-lo: na descida em que ela está em end_da, AD_EAGER_GAP
// descidas após a apresentação do bloco anterior (latência fixa do legado, sem
// observar sinais internos). A FSM segue então end_da -> conf_da, sem passar
// por idle_da; end_associate_o só sobe após o último bloco. O monitor conta
// essas transições apenas para conferir que o atalho foi usado.
module ascon_latency_tb;

  `include "test_vectors.sv"

  localparam time CLK_HALF_PERIOD = 50ns;
  localparam int VECTOR_COUNT = 800;
  // Descidas entre a apresentação de um bloco de AD e a do seguinte no modo
  // EAGER_AD: aceitação (conf_da), start_da, 4 ciclos em da e end_da.
  localparam int AD_EAGER_GAP = 7;

  typedef struct {
    int           count;
    bit [7:0]     size;
    bit [127:0]   key;
    bit [127:0]   nonce;
    bit [7:0]     pt[];
    bit [7:0]     ad[];
    bit [447:0]   expected_ct;
  } test_vector_t;

  test_vector_t test_vectors[VECTOR_COUNT];

  logic         clock_i;
  logic         resetb_i;
  logic         init_i;
  logic         associate_data_i;
  logic         finalisation_i;
  logic         en_reg_ascon_i;
  logic [63:0]  data_i;
  logic         data_valid_i;
  logic [127:0] key_i;
  logic [127:0] nonce_i;

  logic         end_associate_o;
  logic [63:0]  cipher_o;
  logic         cipher_valid_o;
  logic [127:0] tag_o;
  logic         end_tag_o;
  logic         end_initialisation_o;
  logic         end_cipher_o;

  int tests_passed;
  int tests_failed;
  int protocol_errors;
  int output_fd;

  // Monitores de ciclo (amostrados 1 ns após cada borda de subida).
  longint edge_count;
  bit     measuring;
  longint t_accept, t_init, t_ad, t_pt, t_tag;
  int     init_accepts, init_rises, ad_rises, pt_rises, tag_rises;
  int     ad_direct;  // transições end_da -> conf_da
  bit     eager_ad;
  logic   prev_init_o, prev_ad_o, prev_pt_o, prev_tag_o;
  string  prev_state;

  ascon dut (
      .clock_i,
      .resetb_i,
      .init_i,
      .associate_data_i,
      .finalisation_i,
      .en_reg_ascon_i,
      .data_i,
      .data_valid_i,
      .key_i,
      .nonce_i,
      .end_associate_o,
      .cipher_o,
      .cipher_valid_o,
      .tag_o,
      .end_tag_o,
      .end_initialisation_o,
      .end_cipher_o
  );

  always #CLK_HALF_PERIOD clock_i = ~clock_i;

  always @(posedge clock_i) begin
    string state_name;
    #1;
    edge_count++;
    state_name = dut.U0.Ep.name();
    if (measuring) begin
      // Aceitação de init pela FSM: transição idle -> conf_init.
      if (prev_state == "idle" && state_name == "conf_init") begin
        t_accept = edge_count;
        init_accepts++;
      end
      if (prev_state == "end_da" && state_name == "conf_da") ad_direct++;
      if (end_initialisation_o === 1'b1 && prev_init_o !== 1'b1) begin
        t_init = edge_count;
        init_rises++;
      end
      if (end_associate_o === 1'b1 && prev_ad_o !== 1'b1) begin
        t_ad = edge_count;
        ad_rises++;
      end
      if (end_cipher_o === 1'b1 && prev_pt_o !== 1'b1) begin
        t_pt = edge_count;
        pt_rises++;
      end
      if (end_tag_o === 1'b1 && prev_tag_o !== 1'b1) begin
        if (tag_rises == 0) t_tag = edge_count;
        tag_rises++;
      end
    end
    prev_state = state_name;
    prev_init_o = end_initialisation_o;
    prev_ad_o   = end_associate_o;
    prev_pt_o   = end_cipher_o;
    prev_tag_o  = end_tag_o;
  end

  function automatic logic [63:0] pack_block(
      input bit [7:0] bytes[],
      input int       first_byte
  );
    logic [63:0] block;
    block = '0;
    for (int byte_index = 0; byte_index < 8; byte_index++) begin
      block[63-(byte_index*8) -: 8] = bytes[first_byte+byte_index];
    end
    return block;
  endfunction

  function automatic int padding_bits(input bit [7:0] bytes[]);
    for (int byte_index = 0; byte_index < bytes.size(); byte_index++) begin
      if (bytes[byte_index] == 8'h80) begin
        bit valid_padding;
        valid_padding = 1'b1;
        for (int following = byte_index + 1; following < bytes.size(); following++) begin
          if (bytes[following] != 8'h00) valid_padding = 1'b0;
        end
        if (valid_padding) return (bytes.size() - byte_index) * 8;
      end
    end
    return 0;
  endfunction

  task automatic clear_controls();
    init_i           = 1'b0;
    associate_data_i = 1'b0;
    finalisation_i   = 1'b0;
    en_reg_ascon_i   = 1'b0;
    data_i            = '0;
    data_valid_i      = 1'b0;
  endtask

  task automatic reset_dut();
    clear_controls();
    resetb_i = 1'b1;
    repeat (3) @(posedge clock_i);
    @(negedge clock_i);
    resetb_i = 1'b0;
    repeat (2) @(posedge clock_i);
  endtask

  task automatic pulse_initialization();
    @(negedge clock_i);
    init_i = 1'b1;
    @(negedge clock_i);
    init_i = 1'b0;
    wait (end_initialisation_o === 1'b1);
  endtask

  task automatic process_associated_block(input logic [63:0] block);
    @(negedge clock_i);
    data_i            = block;
    associate_data_i = 1'b1;
    data_valid_i      = 1'b1;
    @(negedge clock_i);
    associate_data_i = 1'b0;
    data_valid_i      = 1'b0;
    wait (end_associate_o === 1'b1);
  endtask

  // Modo EAGER_AD: blocos intermediários não esperam end_associate_o; a
  // próxima chamada apresenta o bloco seguinte na descida AD_EAGER_GAP.
  task automatic process_associated_block_eager(
      input logic [63:0] block,
      input bit          last_block
  );
    @(negedge clock_i);
    data_i            = block;
    associate_data_i = 1'b1;
    data_valid_i      = 1'b1;
    @(negedge clock_i);
    associate_data_i = 1'b0;
    data_valid_i      = 1'b0;
    if (last_block) wait (end_associate_o === 1'b1);
    else repeat (AD_EAGER_GAP - 2) @(negedge clock_i);
  endtask

  task automatic process_plaintext_block(
      input  logic [63:0] plaintext,
      output logic [63:0] ciphertext
  );
    @(negedge clock_i);
    data_i          = plaintext;
    en_reg_ascon_i = 1'b1;
    data_valid_i    = 1'b1;
    @(negedge clock_i);
    en_reg_ascon_i = 1'b0;
    data_valid_i    = 1'b0;
    wait (end_cipher_o === 1'b1);
    ciphertext = cipher_o;
  endtask

  task automatic finalize_and_read_outputs(
      input  logic [63:0]  final_plaintext,
      output logic [63:0]  final_ciphertext,
      output logic [127:0] tag
  );
    @(negedge clock_i);
    data_i          = final_plaintext;
    finalisation_i = 1'b1;
    en_reg_ascon_i = 1'b1;
    data_valid_i    = 1'b1;
    @(negedge clock_i);
    finalisation_i = 1'b0;
    en_reg_ascon_i = 1'b0;
    data_valid_i    = 1'b0;
    wait (end_tag_o === 1'b1);
    final_ciphertext = cipher_o;
    tag              = tag_o;
  endtask

  task automatic run_vector(input int vector_index);
    logic [319:0] received_cipher;
    logic [447:0] received_ct;
    logic [127:0] received_tag;
    logic [63:0]  cipher_block;
    int padding_size;
    int ad_bytes, pt_bytes, ad_blocks, pt_blocks;
    bit pass;

    received_cipher = '0;
    received_ct     = '0;
    received_tag    = '0;

    reset_dut();
    // Zera os monitores com o núcleo em idle, antes do pulso de init.
    @(negedge clock_i);
    t_accept = -1; t_init = -1; t_ad = -1; t_pt = -1; t_tag = -1;
    init_accepts = 0; init_rises = 0; ad_rises = 0; pt_rises = 0; tag_rises = 0;
    ad_direct = 0;
    measuring = 1'b1;
    key_i   = test_vectors[vector_index].key;
    nonce_i = test_vectors[vector_index].nonce;

    pulse_initialization();

    for (int byte_index = 0;
         byte_index < test_vectors[vector_index].ad.size();
         byte_index += 8) begin
      if (eager_ad)
        process_associated_block_eager(
            pack_block(test_vectors[vector_index].ad, byte_index),
            byte_index + 8 >= test_vectors[vector_index].ad.size());
      else
        process_associated_block(pack_block(test_vectors[vector_index].ad, byte_index));
    end

    // Como em ascon_tb.sv: o último bloco (com padding v1.2) é absorvido na
    // transição de finalização, que também disponibiliza seu ciphertext.
    for (int byte_index = 0;
         byte_index < test_vectors[vector_index].pt.size() - 8;
         byte_index += 8) begin
      process_plaintext_block(
          pack_block(test_vectors[vector_index].pt, byte_index),
          cipher_block
      );
      received_cipher = {received_cipher[255:0], cipher_block};
    end

    finalize_and_read_outputs(
        pack_block(
            test_vectors[vector_index].pt,
            test_vectors[vector_index].pt.size() - 8
        ),
        cipher_block,
        received_tag
    );
    received_cipher = {received_cipher[255:0], cipher_block};
    // Garante que o monitor já registrou a borda de end_tag_o.
    @(negedge clock_i);
    measuring = 1'b0;

    padding_size = padding_bits(test_vectors[vector_index].pt);
    received_cipher = received_cipher >> padding_size;
    received_ct = {received_cipher, received_tag};

    pass = (received_ct === test_vectors[vector_index].expected_ct);
    if (pass) begin
      tests_passed++;
    end else begin
      tests_failed++;
      if (tests_failed <= 10) begin
        $display("[LAT_V12] FAIL vector %0d", test_vectors[vector_index].count);
        $display("[LAT_V12] expected: %h", test_vectors[vector_index].expected_ct);
        $display("[LAT_V12] received: %h", received_ct);
      end
    end

    ad_blocks = test_vectors[vector_index].ad.size() / 8;
    pt_blocks = test_vectors[vector_index].pt.size() / 8;
    ad_bytes  = (test_vectors[vector_index].ad.size() * 8 -
                 padding_bits(test_vectors[vector_index].ad)) / 8;
    pt_bytes  = (test_vectors[vector_index].pt.size() * 8 - padding_size) / 8;

    // Cada fase deve ter exatamente um início/fim observável por bloco.
    // No modo EAGER_AD, só o último bloco de AD passa por idle_da.
    if (init_accepts != 1 || init_rises != 1 ||
        ad_rises != (eager_ad ? 1 : ad_blocks) ||
        ad_direct != (eager_ad ? ad_blocks - 1 : 0) ||
        pt_rises != pt_blocks - 1 || tag_rises != 1 ||
        !(t_accept < t_init && t_init < t_ad && t_ad < t_pt && t_pt < t_tag)) begin
      protocol_errors++;
      $display("[LAT_V12] PROTOCOL vector %0d accepts=%0d init=%0d ad=%0d direct=%0d pt=%0d tag=%0d",
               test_vectors[vector_index].count, init_accepts, init_rises, ad_rises,
               ad_direct, pt_rises, tag_rises);
    end

    // vetor count ad_bytes pt_bytes ad_blocos pt_blocos total init ad pt fin ok
    $fdisplay(output_fd, "%0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d",
              vector_index, test_vectors[vector_index].count, ad_bytes, pt_bytes,
              ad_blocks, pt_blocks, t_tag - t_accept, t_init - t_accept,
              t_ad - t_init, t_pt - t_ad, t_tag - t_pt, pass);
  endtask

  initial begin
    string output_name;
    clock_i     = 1'b0;
    resetb_i    = 1'b1;
    key_i       = '0;
    nonce_i     = '0;
    tests_passed = 0;
    tests_failed = 0;
    protocol_errors = 0;
    edge_count = 0;
    measuring = 1'b0;
    prev_state = "";
    clear_controls();

    eager_ad = $test$plusargs("EAGER_AD");
    if (!$value$plusargs("OUT=%s", output_name)) output_name = "latency_v12.txt";
    output_fd = $fopen(output_name, "w");
    if (!output_fd) $fatal(1, "Cannot open %s", output_name);
    $fdisplay(output_fd,
              "# vector count ad_bytes pt_bytes ad_blocks pt_blocks total init ad pt fin pass");

    init_test_vectors();

    for (int vector_index = 0; vector_index < VECTOR_COUNT; vector_index++) begin
      run_vector(vector_index);
    end
    $fclose(output_fd);

    if (eager_ad) $display("[LAT_V12] AD_MODE: EAGER");
    else $display("[LAT_V12] AD_MODE: LEGACY");
    $display("[LAT_V12] CASES: %0d", VECTOR_COUNT);
    $display("[LAT_V12] PASSED: %0d", tests_passed);
    $display("[LAT_V12] FAILED: %0d", tests_failed);
    $display("[LAT_V12] PROTOCOL_ERRORS: %0d", protocol_errors);
    if (tests_failed != 0 || protocol_errors != 0) $fatal(1, "Legacy latency measurement failed");
    $display("[LAT_V12] PASS");
    $finish;
  end

  initial begin
    #1s;
    $fatal(1, "Timeout while measuring legacy latency");
  end

endmodule
