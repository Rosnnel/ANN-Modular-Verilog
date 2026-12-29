`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// One output neuron: ten parallel products, registered balanced reduction and
// signed linear output quantization.
module ANNOutputNeuronLinear #(
    parameter DataWidth = 18,
    parameter FracWidth = 12,
    parameter InputCount = 10
)
(clk,reset,InputData,WeightData,BiasData,
 EnMult,EnAdd0,EnAdd1,EnAdd2,EnOutput,NeuronOut);

    localparam MulWidth = 2*DataWidth,
               AccWidth = MulWidth+4;

    input clk,reset,EnMult,EnAdd0,EnAdd1,EnAdd2,EnOutput;
    input [InputCount*DataWidth-1:0] InputData,WeightData;
    input signed [DataWidth-1:0] BiasData;
    output reg signed [DataWidth-1:0] NeuronOut;

    wire signed [DataWidth-1:0] InputArray [0:InputCount-1];
    wire signed [DataWidth-1:0] WeightArray [0:InputCount-1];
    wire signed [MulWidth-1:0] Product [0:InputCount-1];
    reg signed [MulWidth-1:0] ProductReg [0:InputCount-1];
    wire signed [AccWidth-1:0] ProductExtended [0:InputCount-1];

    genvar InputIndex;
    generate
        for(InputIndex=0;InputIndex<InputCount;InputIndex=InputIndex+1)
        begin:ParallelInputs
            assign InputArray[InputIndex] =
                InputData[InputIndex*DataWidth +: DataWidth];
            assign WeightArray[InputIndex] =
                WeightData[InputIndex*DataWidth +: DataWidth];
            (* multstyle = "dsp" *) wire signed [MulWidth-1:0] MultiplierOut;
            assign MultiplierOut = $signed(InputArray[InputIndex]) *
                                   $signed(WeightArray[InputIndex]);
            assign Product[InputIndex] = MultiplierOut;
            assign ProductExtended[InputIndex] =
                {{(AccWidth-MulWidth){ProductReg[InputIndex][MulWidth-1]}},
                 ProductReg[InputIndex]};
        end
    endgenerate

    integer MultIndex;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            for(MultIndex=0;MultIndex<InputCount;MultIndex=MultIndex+1)
                ProductReg[MultIndex] <= 0;
        end
        else if(EnMult)
        begin
            for(MultIndex=0;MultIndex<InputCount;MultIndex=MultIndex+1)
                ProductReg[MultIndex] <= Product[MultIndex];
        end
    end

    wire signed [AccWidth-1:0] BiasAligned;
    assign BiasAligned =
        $signed({{(AccWidth-DataWidth){BiasData[DataWidth-1]}},BiasData}) <<< FracWidth;

    reg signed [AccWidth-1:0] AddReg0 [0:4];
    reg signed [AccWidth-1:0] AddReg1 [0:2];
    reg signed [AccWidth-1:0] AddReg2 [0:1];

    integer AddIndex;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            for(AddIndex=0;AddIndex<5;AddIndex=AddIndex+1)
                AddReg0[AddIndex] <= 0;
        end
        else if(EnAdd0)
        begin
            AddReg0[0] <= $signed(ProductExtended[0]) + $signed(ProductExtended[1]);
            AddReg0[1] <= $signed(ProductExtended[2]) + $signed(ProductExtended[3]);
            AddReg0[2] <= $signed(ProductExtended[4]) + $signed(ProductExtended[5]);
            AddReg0[3] <= $signed(ProductExtended[6]) + $signed(ProductExtended[7]);
            AddReg0[4] <= $signed(ProductExtended[8]) + $signed(ProductExtended[9]);
        end
    end

    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            AddReg1[0] <= 0;
            AddReg1[1] <= 0;
            AddReg1[2] <= 0;
        end
        else if(EnAdd1)
        begin
            AddReg1[0] <= $signed(AddReg0[0]) + $signed(AddReg0[1]);
            AddReg1[1] <= $signed(AddReg0[2]) + $signed(AddReg0[3]);
            AddReg1[2] <= $signed(AddReg0[4]) + $signed(BiasAligned);
        end
    end

    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            AddReg2[0] <= 0;
            AddReg2[1] <= 0;
        end
        else if(EnAdd2)
        begin
            AddReg2[0] <= $signed(AddReg1[0]) + $signed(AddReg1[1]);
            AddReg2[1] <= AddReg1[2];
        end
    end

    wire signed [AccWidth-1:0] LinearSum;
    assign LinearSum = $signed(AddReg2[0]) + $signed(AddReg2[1]);

    localparam signed [AccWidth-1:0] RoundValue = 1 << (FracWidth-1);
    localparam signed [AccWidth-1:0] MaxDataValue = (1 << (DataWidth-1))-1;
    localparam signed [AccWidth-1:0] MinDataValue = -(1 << (DataWidth-1));

    function [DataWidth-1:0] LinearQuantize;
        input signed [AccWidth-1:0] Value;
        reg signed [AccWidth-1:0] ShiftedValue;
        begin
            ShiftedValue = (Value+RoundValue) >>> FracWidth;
            if(ShiftedValue >= MaxDataValue)
                LinearQuantize = MaxDataValue[DataWidth-1:0];
            else if(ShiftedValue <= MinDataValue)
                LinearQuantize = MinDataValue[DataWidth-1:0];
            else
                LinearQuantize = ShiftedValue[DataWidth-1:0];
        end
    endfunction

    always@(posedge clk or posedge reset)
    begin
        if(reset)
            NeuronOut <= 0;
        else if(EnOutput)
            NeuronOut <= LinearQuantize(LinearSum);
    end

endmodule
