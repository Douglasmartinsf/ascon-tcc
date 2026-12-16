`timescale 1ns / 1ps

// Monitor da simulação com netlist (GLS): anota o SDF na instância do DUT e
// registra a atividade de chaveamento (SAIF) somente nas janelas ativas das
// operações. Cada janela vai da borda de relógio em que a inicialização é
// aceita até a subida de end_tag_o da mesma operação; entre operações (reset
// do testbench, espera do próximo init) a contagem fica suspensa. O VCS
// acumula as janelas: a DURATION do SAIF é a soma delas, igual a WINDOW_NS.
// Assim os dois topos são medidos em janelas equivalentes, sem o reset que o
// testbench legado aplica entre vetores. É compilado como um segundo topo,
// sem alterar o testbench que instancia o DUT. Defines obrigatórios
// (passados por sim/run_gls_vcs.sh):
//   GLS_DUT          caminho hierárquico da instância (ex.: ascon_tb.dut)
//   GLS_DUT_NAME     o mesmo caminho como string, para $toggle_report
//   GLS_HAS_INIT_READY  (opcional) o DUT tem init_ready_o; a inicialização
//                    é aceita com init_i && init_ready_o. Sem ele (legado), basta
//                    init_i, que o testbench só pulsa com a FSM ociosa.
//   GLS_SDF          arquivo SDF da execução DC (string)
//   GLS_SAIF         arquivo SAIF de saída (string)
//   GLS_OPERATIONS   número de operações a registrar
//   GLS_PERIOD_NS    período do clock do testbench, só para o relatório
module gls_saif_monitor;
  realtime first_ns, window_start_ns, last_stop_ns, window_ns;
  int operations;
  bit started, counting, stopped;

  initial begin
    started = 0;
    counting = 0;
    stopped = 0;
    operations = 0;
    window_ns = 0.0;
    last_stop_ns = -1.0;
    $sdf_annotate(`GLS_SDF, `GLS_DUT, , , "MAXIMUM");
    $set_gate_level_monitoring("on");
    $set_toggle_region(`GLS_DUT);
  end

`ifdef GLS_HAS_INIT_READY
  wire init_accept = `GLS_DUT.init_i & `GLS_DUT.init_ready_o;
`else
  wire init_accept = `GLS_DUT.init_i;
`endif

  always @(posedge `GLS_DUT.clock_i) begin
    if (!stopped && !counting && init_accept === 1'b1) begin
      window_start_ns = $realtime;
      if (!started) first_ns = $realtime;
      started = 1;
      counting = 1;
      $toggle_start;
    end
  end

  function automatic void finish_operation();
    $toggle_stop;
    counting = 0;
    last_stop_ns = $realtime;
    window_ns += $realtime - window_start_ns;
    operations++;
    if (operations == `GLS_OPERATIONS) begin
      $toggle_report(`GLS_SAIF, 1.0e-9, `GLS_DUT_NAME);
      stopped = 1;
    end
  endfunction

  always @(posedge `GLS_DUT.end_tag_o) begin
    if (counting) finish_operation();
  end

  final begin
    // ascon_tb chama $finish no mesmo instante em que vê a última end_tag_o.
    // Se aquele processo rodou antes deste monitor, a borda é contada aqui,
    // no mesmo tempo simulado, e a janela continua exata.
    if (counting && `GLS_DUT.end_tag_o === 1'b1 && last_stop_ns != $realtime)
      finish_operation();
    $display("[GLS] OPERATIONS: %0d", operations);
    if (stopped) begin
      $display("[GLS] WINDOW_NS: %0.3f", window_ns);
      $display("[GLS] WINDOW_CYCLES: %0.3f", window_ns / `GLS_PERIOD_NS);
      $display("[GLS] SPAN_NS: %0.3f", last_stop_ns - first_ns);
      $display("[GLS] PERIOD_NS: %0.3f", `GLS_PERIOD_NS);
      $display("[GLS] SAIF: %s", `GLS_SAIF);
      $display("[GLS] SAIF_INSTANCE: %s", `GLS_DUT_NAME);
    end else begin
      $display("[GLS] WINDOW: INCOMPLETE");
    end
  end
endmodule : gls_saif_monitor
