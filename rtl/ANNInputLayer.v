`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// Builds [e(k), e(k-1), e(k-2), u(k-1), u(k-2)] from raw ADC/PWM integers and
// registers the five features through explicit input-feature instances.
module ANNInputLayer #(
    parameter SysClk = 50000000,
    parameter PWMFreq = 80000,
    parameter ADCWidth = 10,
    parameter GuardBits = 2,
    parameter FracWidth = $clog2(SysClk/PWMFreq)+GuardBits,
    parameter DataWidth = 18,
    parameter InitDutyPercent = 58
)
(clk,reset,EnCapture,VRef,ADCData,DutyFeedback,InputData);

    localparam InputCount = 5,
               DCMax = SysClk/PWMFreq,
               DCWidth = $clog2(DCMax),
               NormalizeShift = FracWidth-ADCWidth,
               InitDutyCount = (DCMax*InitDutyPercent)/100,
               InitDutyFeatureInteger =
                   ((InitDutyCount << FracWidth)+(DCMax/2))/DCMax;

    input clk,reset,EnCapture;
    input [ADCWidth-1:0] VRef,ADCData;
    input [DCWidth-1:0] DutyFeedback;
    output [InputCount*DataWidth-1:0] InputData;

    wire signed [ADCWidth:0] ErrorRaw;
    wire signed [DataWidth-1:0] ErrorExtended,ErrorQ;
    wire [DataWidth+DCWidth:0] DutyFeedbackScaled,DutyFeedbackQuotient;
    wire DutyFeedbackOverflow;
    wire signed [DataWidth-1:0] DutyFeedbackQ;

    localparam [DataWidth+DCWidth:0] DCMaxValue = DCMax;
    localparam [DataWidth-1:0] MaxFeatureQ =
        {1'b0,{(DataWidth-1){1'b1}}};
    localparam signed [DataWidth-1:0] InitDutyFeatureQ =
        InitDutyFeatureInteger[DataWidth-1:0];

    assign ErrorRaw = $signed({1'b0,VRef}) - $signed({1'b0,ADCData});
    assign ErrorExtended =
        {{(DataWidth-ADCWidth-1){ErrorRaw[ADCWidth]}},ErrorRaw};
    assign ErrorQ = $signed(ErrorExtended) <<< NormalizeShift;

    assign DutyFeedbackScaled =
        ({{(DataWidth+1){1'b0}},DutyFeedback} << FracWidth) + (DCMax/2);
    assign DutyFeedbackQuotient = DutyFeedbackScaled/DCMaxValue;
    assign DutyFeedbackOverflow =
        |DutyFeedbackQuotient[DataWidth+DCWidth:DataWidth-1];
    assign DutyFeedbackQ = $signed(DutyFeedbackOverflow ? MaxFeatureQ :
                                   DutyFeedbackQuotient[DataWidth-1:0]);

    reg signed [DataWidth-1:0] ErrorZ1,ErrorZ2,DutyZ1;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            ErrorZ1 <= 0;
            ErrorZ2 <= 0;
            DutyZ1 <= InitDutyFeatureQ;
        end
        else if(EnCapture)
        begin
            ErrorZ2 <= ErrorZ1;
            ErrorZ1 <= ErrorQ;
            DutyZ1 <= DutyFeedbackQ;
        end
    end

    wire signed [DataWidth-1:0] Input0,Input1,Input2,Input3,Input4;

    ANNInputNeuron #(.DataWidth(DataWidth)) ErrorCurrentNeuron (
        .clk(clk),.reset(reset),.EnCapture(EnCapture),
        .FeatureIn(ErrorQ),.FeatureOut(Input0)
    );

    ANNInputNeuron #(.DataWidth(DataWidth)) ErrorDelay1Neuron (
        .clk(clk),.reset(reset),.EnCapture(EnCapture),
        .FeatureIn(ErrorZ1),.FeatureOut(Input1)
    );

    ANNInputNeuron #(.DataWidth(DataWidth)) ErrorDelay2Neuron (
        .clk(clk),.reset(reset),.EnCapture(EnCapture),
        .FeatureIn(ErrorZ2),.FeatureOut(Input2)
    );

    // DutyFeedback is the command already applied while u(k) is calculated,
    // hence it is u(k-1).  DutyZ1 contains the value captured one transaction
    // earlier and therefore represents u(k-2).
    ANNInputNeuron #(.DataWidth(DataWidth)) OutputDelay1Neuron (
        .clk(clk),.reset(reset),.EnCapture(EnCapture),
        .FeatureIn(DutyFeedbackQ),.FeatureOut(Input3)
    );

    ANNInputNeuron #(.DataWidth(DataWidth)) OutputDelay2Neuron (
        .clk(clk),.reset(reset),.EnCapture(EnCapture),
        .FeatureIn(DutyZ1),.FeatureOut(Input4)
    );

    assign InputData = {Input4,Input3,Input2,Input1,Input0};

endmodule
