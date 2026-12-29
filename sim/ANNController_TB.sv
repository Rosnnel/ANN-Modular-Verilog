`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Banco para la edicion de simulacion. Condiciones en LICENSE.
module ANNController_TB;
    reg clk = 0, reset = 1, StartANN = 0;
    reg [9:0] VRef = 0, DataIn = 0, DutyFeedback = 0;
    wire [9:0] DataOut;
    wire ANNReady;
    integer fd, total, target, step, remaining;
    reg [9:0] previous;

    always #5 clk = ~clk;
    ANNController dut(clk,reset,StartANN,VRef,DataIn,DutyFeedback,DataOut,ANNReady);

    initial
    begin
        repeat(2) @(negedge clk);
        if(ANNReady !== 1 || DataOut !== 362)
            $fatal(1,"reset");
        reset = 0;

        // Una transaccion abortada debe borrar tambien el historial.
        StartANN = 1;
        VRef = 999;
        @(negedge clk);
        StartANN = 0;
        repeat(4) @(negedge clk);
        reset = 1;
        #1;
        if(ANNReady !== 1 || DataOut !== 362)
            $fatal(1,"abort");
        @(negedge clk);
        reset = 0;

        fd = $fopen("build/demo/vectors.txt","r");
        if(!fd) $fatal(1,"vectors");
        for(total=0;total<260;total=total+1)
        begin
            remaining = $fscanf(fd,"%d %d %d %d",VRef,DataIn,DutyFeedback,target);
            if(remaining != 4 || ANNReady !== 1)
                $fatal(1,"input %0d",total);
            previous = DataOut;
            StartANN = 1;
            @(negedge clk);
            // Durante el calculo se cambian las entradas y se inyecta un pulso.
            DataIn = ~DataIn;
            VRef = ~VRef;
            DutyFeedback = 0;
            for(step=0;step<10;step=step+1)
            begin
                if(ANNReady !== 0 || DataOut !== previous)
                    $fatal(1,"early output %0d / %0d",total,step);
                StartANN = (step == 2);
                @(negedge clk);
            end
            if(ANNReady !== 1 || DataOut !== target[9:0])
                $fatal(1,"case %0d got %0d expected %0d",total,DataOut,target);
        end
        $fclose(fd);
        $display("PASS ANN 260 cases | 10 cycles | reset and busy");
        $finish;
    end
endmodule
