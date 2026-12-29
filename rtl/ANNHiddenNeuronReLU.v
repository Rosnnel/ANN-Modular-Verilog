`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// One hidden neuron: five parallel products, registered balanced adder tree,
// aligned bias, signed Q quantization and ReLU activation.
module ANNHiddenNeuronReLU #(
    parameter DataWidth = 18,
    parameter FracWidth = 12,
    parameter InputCount = 5
)
(clk,reset,InputData,WeightData,BiasData,
 EnMult,EnAdd0,EnAdd1,EnActivation,NeuronOut);

    localparam MulWidth = 2*DataWidth,
               AccWidth = MulWidth+3;

    input clk,reset,EnMult,EnAdd0,EnAdd1,EnActivation;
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

    // ADD0 reduces six terms (five products plus bias) to three pair sums.
    // No quantization occurs inside the tree, so moving the bias into this
    // level is mathematically exact at the selected accumulator width.
    reg signed [AccWidth-1:0] AddReg0A,AddReg0B,AddReg0C;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            AddReg0A <= 0;
            AddReg0B <= 0;
            AddReg0C <= 0;
        end
        else if(EnAdd0)
        begin
            AddReg0A <= $signed(ProductExtended[0]) + $signed(ProductExtended[1]);
            AddReg0B <= $signed(ProductExtended[2]) + $signed(ProductExtended[3]);
            AddReg0C <= $signed(ProductExtended[4]) + $signed(BiasAligned);
        end
    end

    reg signed [AccWidth-1:0] AddReg1A,AddReg1B;
    always@(posedge clk or posedge reset)
    begin
        if(reset)
        begin
            AddReg1A <= 0;
            AddReg1B <= 0;
        end
        else if(EnAdd1)
        begin
            AddReg1A <= $signed(AddReg0A) + $signed(AddReg0B);
            AddReg1B <= AddReg0C;
        end
    end

    wire signed [AccWidth-1:0] ActivationSum;
    assign ActivationSum = $signed(AddReg1A) + $signed(AddReg1B);

    localparam signed [AccWidth-1:0] RoundValue = 1 << (FracWidth-1);
    localparam signed [AccWidth-1:0] MaxDataValue = (1 << (DataWidth-1))-1;

    function [DataWidth-1:0] ReLUQuantize;
        input signed [AccWidth-1:0] Value;
        reg signed [AccWidth-1:0] ShiftedValue;
        begin
            if(Value <= 0)
                ReLUQuantize = 0;
            else
            begin
                ShiftedValue = (Value+RoundValue) >>> FracWidth;
                if(ShiftedValue >= MaxDataValue)
                    ReLUQuantize = MaxDataValue[DataWidth-1:0];
                else
                    ReLUQuantize = ShiftedValue[DataWidth-1:0];
            end
        end
    endfunction

    always@(posedge clk or posedge reset)
    begin
        if(reset)
            NeuronOut <= 0;
        else if(EnActivation)
            NeuronOut <= ReLUQuantize(ActivationSum);
    end

endmodule
