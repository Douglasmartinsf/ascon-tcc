`timescale 1ns / 1ps

// Monitor da simulação com netlist (GLS): anota o SDF na instância do DUT e
// registra a atividade de chaveamento (SAIF) exatamente na janela das
// operações, da primeira subida de init_i até a subida de end_tag_o da última
// operação. É compilado como um segundo topo, sem alterar o testbench que
// instancia o DUT. Defines obrigatórios (passados por sim/run_gls_vcs.sh):
//   GLS_DUT         caminho hierárquico da instância (ex.: ascon_tb.dut)
//   GLS_DUT_NAME    o mesmo caminho como string, para $toggle_report
//   GLS_SDF         arquivo SDF da execução DC (string)
//   GLS_SAIF        arquivo SAIF de saída (string)
//   GLS_OPERATIONS  número de operações (end_tag_o) que fecham a janela
//   GLS_PERIOD_NS   período do clock do testbench, só para o relatório
module gls_saif_monitor;
  realtime start_ns, stop_ns, last_tag_ns;
  int operations;
  bit started, stopped;

  initial begin
    started = 0;
    stopped = 0;
    operations = 0;
    last_tag_ns = -1.0;
    $sdf_annotate(`GLS_SDF, `GLS_DUT, , , "MAXIMUM");
    $set_gate_level_monitoring("on");
    $set_toggle_region(`GLS_DUT);
    @(posedge `GLS_DUT.init_i);
    start_ns = $realtime;
    started = 1;
    $toggle_start;
  end

  function automatic void stop_window();
    stop_ns = $realtime;
    $toggle_stop;
    $toggle_report(`GLS_SAIF, 1.0e-9, `GLS_DUT_NAME);
    stopped = 1;
  endfunction

  function automatic void count_operation();
    operations++;
    last_tag_ns = $realtime;
    if (operations == `GLS_OPERATIONS) stop_window();
  endfunction

  always @(posedge `GLS_DUT.end_tag_o) begin
    if (started && !stopped) count_operation();
  end

  final begin
    // ascon_tb chama $finish no mesmo instante em que vê a última end_tag_o.
    // Se aquele processo rodou antes deste monitor, a borda é contada aqui,
    // no mesmo tempo simulado, e a janela continua exata.
    if (started && !stopped && `GLS_DUT.end_tag_o === 1'b1 && last_tag_ns != $realtime)
      count_operation();
    $display("[GLS] OPERATIONS: %0d", operations);
    if (stopped) begin
      $display("[GLS] WINDOW_START_NS: %0.3f", start_ns);
      $display("[GLS] WINDOW_STOP_NS: %0.3f", stop_ns);
      $display("[GLS] WINDOW_NS: %0.3f", stop_ns - start_ns);
      $display("[GLS] WINDOW_CYCLES: %0.3f", (stop_ns - start_ns) / `GLS_PERIOD_NS);
      $display("[GLS] SAIF: %s", `GLS_SAIF);
      $display("[GLS] SAIF_INSTANCE: %s", `GLS_DUT_NAME);
    end else begin
      $display("[GLS] WINDOW: INCOMPLETE");
    end
  end
endmodule : gls_saif_monitor
