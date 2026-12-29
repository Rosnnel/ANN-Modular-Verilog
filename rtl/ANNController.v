`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// Fully parallel, pipelined 5-10-1 MLP controller with integer input and output interfaces.
// DataIn and VRef are raw, unsigned ADC codes.  For ADCWidth=10 their range
// is 0..1023; no external fixed-point conversion is required.
// DataOut is an unsigned PWM compare count, not a Q5.12 value.
// Network input order: e[k], e[k-1], e[k-2], u[k-1], u[k-2].
// u[k-1] is the previous PWM duty actually applied to the converter,
// normalized internally with respect to DCMax.  u[k-2] is held by the input
// layer from the preceding accepted transaction.
module ANNController #(
    parameter SysClk = 50000000,
    parameter PWMFreq = 80000,
    parameter ADCWidth = 10,
    parameter IntegerWidth = 5,
    parameter GuardBits = 2,
    parameter FracWidth = $clog2(SysClk/PWMFreq)+GuardBits,
    parameter DataWidth = 1+IntegerWidth+FracWidth,
    parameter DutyLimitPercent = 95,
    parameter InitDutyPercent = 58,
    parameter W1File = "build/demo/w1.hex",
    parameter B1File = "build/demo/b1.hex",
    parameter W2File = "build/demo/w2.hex",
    parameter B2File = "build/demo/b2.hex"
)
(clk,reset,StartANN,VRef,DataIn,DutyFeedback,DataOut,ANNReady);

    localparam InputCount = 5,
               HiddenCount = 10,
               DCMax = SysClk/PWMFreq,
               DCWidth = $clog2(DCMax),
               DutyMaxCount = (DCMax*DutyLimitPercent)/100,
               InitDutyCount = (DCMax*InitDutyPercent)/100;

    input clk,reset,StartANN;
    input [ADCWidth-1:0] VRef,DataIn;
    input [DCWidth-1:0] DutyFeedback;
    output reg [DCWidth-1:0] DataOut;
    output reg ANNReady;

    /////////// Input layer ///////////
    // The input neurons own raw-integer conversion, temporal history and the
    // feature registers.  The controller only schedules their capture.
    reg InputRegEn;
    wire [InputCount*DataWidth-1:0] ANNInputData;

    ANNInputLayer #(
        .SysClk(SysClk),
        .PWMFreq(PWMFreq),
        .ADCWidth(ADCWidth),
        .GuardBits(GuardBits),
        .FracWidth(FracWidth),
        .DataWidth(DataWidth),
        .InitDutyPercent(InitDutyPercent)
    ) InputLayer (
        .clk(clk),
        .reset(reset),
        .EnCapture(InputRegEn),
        .VRef(VRef),
        .ADCData(DataIn),
        .DutyFeedback(DutyFeedback),
        .InputData(ANNInputData)
    );

    /////////// Hidden layer ///////////
    reg EnHiddenMult,EnHiddenAdd0,EnHiddenAdd1,EnHiddenActivation;
    wire [HiddenCount*DataWidth-1:0] HiddenData;

    ANNHiddenLayer #(
        .DataWidth(DataWidth),
        .FracWidth(FracWidth),
        .InputCount(InputCount),
        .HiddenCount(HiddenCount),
        .W1File(W1File),
        .B1File(B1File)
    ) HiddenLayer (
        .clk(clk),
        .reset(reset),
        .InputData(ANNInputData),
        .EnMult(EnHiddenMult),
        .EnAdd0(EnHiddenAdd0),
        .EnAdd1(EnHiddenAdd1),
        .EnActivation(EnHiddenActivation),
        .HiddenData(HiddenData)
    );

    /////////// Output layer ///////////
    reg EnOutputMult,EnOutputAdd0,EnOutputAdd1,EnOutputAdd2,EnOutputQuantize;
    wire signed [DataWidth-1:0] ControlQ;
    ANNOutputLayer #(
        .DataWidth(DataWidth),
        .FracWidth(FracWidth),
        .HiddenCount(HiddenCount),
        .W2File(W2File),
        .B2File(B2File)
    ) OutputLayer (
        .clk(clk),
        .reset(reset),
        .HiddenData(HiddenData),
        .EnMult(EnOutputMult),
        .EnAdd0(EnOutputAdd0),
        .EnAdd1(EnOutputAdd1),
        .EnAdd2(EnOutputAdd2),
        .EnOutput(EnOutputQuantize),
        .ControlQ(ControlQ)
    );

    /////////// Internal Q5.12 duty to unsigned PWM compare count ///////////
    localparam [DCWidth-1:0] DCMaxValue = DCMax[DCWidth-1:0];
    localparam [DCWidth-1:0] DutyMaxValue = DutyMaxCount[DCWidth-1:0];
    localparam [DCWidth-1:0] InitDutyValue = InitDutyCount[DCWidth-1:0];
    localparam [DataWidth+DCWidth:0] ScaleRoundValue = 1 << (FracWidth-1);
    localparam signed [DataWidth-1:0] DutyMaxQ =
        (DutyLimitPercent*(1 << FracWidth))/100;

    (* multstyle = "dsp" *) wire [DataWidth+DCWidth-1:0] DutyScaleProduct;
    wire [DataWidth-1:0] DutyQClamped;
    wire [DataWidth+DCWidth:0] DutyScaleRounded,DutyCountWide;
    wire [DataWidth+DCWidth:0] DutyMaxWide;
    assign DutyQClamped = (ControlQ <= 0) ? {DataWidth{1'b0}} :
                          (ControlQ >= DutyMaxQ) ? DutyMaxQ : ControlQ;
    assign DutyScaleProduct = $unsigned(DutyQClamped) * $unsigned(DCMaxValue);
    assign DutyScaleRounded = {1'b0,DutyScaleProduct} + ScaleRoundValue;
    assign DutyCountWide = DutyScaleRounded >> FracWidth;
    assign DutyMaxWide = {{(DataWidth+1){1'b0}},DutyMaxValue};

    reg ControlRegEn;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
            DataOut <= InitDutyValue;
        else if(ControlRegEn)
        begin
            if(DutyCountWide >= DutyMaxWide)
                DataOut <= DutyMaxValue;
            else
                DataOut <= DutyCountWide[DCWidth-1:0];
        end
    end

    /////////// Pipeline FSM ///////////
    localparam Idle = 4'd0,
               HiddenMUL = 4'd1,
               HiddenADD0 = 4'd2,
               HiddenADD1 = 4'd3,
               HiddenACT = 4'd4,
               OutputMUL = 4'd5,
               OutputADD0 = 4'd6,
               OutputADD1 = 4'd7,
               OutputADD2 = 4'd8,
               OutputQ = 4'd9,
               Control = 4'd10;

    reg [3:0] CS,NS;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
            CS <= Idle;
        else
            CS <= NS;
    end

    always@(*)
    begin
        case(CS)
            Idle:
            begin
                if(StartANN)
                    NS = HiddenMUL;
                else
                    NS = Idle;
            end
            HiddenMUL: NS = HiddenADD0;
            HiddenADD0: NS = HiddenADD1;
            HiddenADD1: NS = HiddenACT;
            HiddenACT: NS = OutputMUL;
            OutputMUL: NS = OutputADD0;
            OutputADD0: NS = OutputADD1;
            OutputADD1: NS = OutputADD2;
            OutputADD2: NS = OutputQ;
            OutputQ: NS = Control;
            Control: NS = Idle;
            default: NS = Idle;
        endcase
    end

    always@(*)
    begin
        InputRegEn = 1'b0;
        EnHiddenMult = 1'b0;
        EnHiddenAdd0 = 1'b0;
        EnHiddenAdd1 = 1'b0;
        EnHiddenActivation = 1'b0;
        EnOutputMult = 1'b0;
        EnOutputAdd0 = 1'b0;
        EnOutputAdd1 = 1'b0;
        EnOutputAdd2 = 1'b0;
        EnOutputQuantize = 1'b0;
        ControlRegEn = 1'b0;
        ANNReady = 1'b0;

        case(CS)
            Idle:
            begin
                InputRegEn = StartANN;
                ANNReady = 1'b1;
            end
            HiddenMUL: EnHiddenMult = 1'b1;
            HiddenADD0: EnHiddenAdd0 = 1'b1;
            HiddenADD1: EnHiddenAdd1 = 1'b1;
            HiddenACT: EnHiddenActivation = 1'b1;
            OutputMUL: EnOutputMult = 1'b1;
            OutputADD0: EnOutputAdd0 = 1'b1;
            OutputADD1: EnOutputAdd1 = 1'b1;
            OutputADD2: EnOutputAdd2 = 1'b1;
            OutputQ: EnOutputQuantize = 1'b1;
            Control: ControlRegEn = 1'b1;
            default:
            begin
                InputRegEn = 1'b0;
                ANNReady = 1'b0;
            end
        endcase
    end

endmodule
