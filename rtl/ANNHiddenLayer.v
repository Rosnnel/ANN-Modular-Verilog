`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// Structural hidden layer.  Its only responsibilities are coefficient storage
// and interconnection of ten independent ReLU neurons.
module ANNHiddenLayer #(
    parameter DataWidth = 18,
    parameter FracWidth = 12,
    parameter InputCount = 5,
    parameter HiddenCount = 10,
    parameter W1File = "build/demo/w1.hex",
    parameter B1File = "build/demo/b1.hex"
)
(clk,reset,InputData,EnMult,EnAdd0,EnAdd1,EnActivation,HiddenData);

    localparam WeightCount = InputCount*HiddenCount;

    input clk,reset,EnMult,EnAdd0,EnAdd1,EnActivation;
    input [InputCount*DataWidth-1:0] InputData;
    output [HiddenCount*DataWidth-1:0] HiddenData;

    // Fifty simultaneous reads are intentionally implemented as distributed
    // logic instead of forcing an unavailable 50-port block RAM.
    (* ramstyle = "logic" *) reg signed [DataWidth-1:0] W1Memory [0:WeightCount-1];
    (* ramstyle = "logic" *) reg signed [DataWidth-1:0] B1Memory [0:HiddenCount-1];

    initial
    begin
        $readmemh(W1File,W1Memory);
        $readmemh(B1File,B1Memory);
    end

    genvar NeuronIndex,InputIndex;
    generate
        for(NeuronIndex=0;NeuronIndex<HiddenCount;NeuronIndex=NeuronIndex+1)
        begin:HiddenNeurons
            wire [InputCount*DataWidth-1:0] NeuronWeights;
            wire signed [DataWidth-1:0] NeuronResult;

            for(InputIndex=0;InputIndex<InputCount;InputIndex=InputIndex+1)
            begin:WeightConnections
                assign NeuronWeights[InputIndex*DataWidth +: DataWidth] =
                    W1Memory[NeuronIndex*InputCount+InputIndex];
            end

            ANNHiddenNeuronReLU #(
                .DataWidth(DataWidth),
                .FracWidth(FracWidth),
                .InputCount(InputCount)
            ) ReLUNeuron (
                .clk(clk),
                .reset(reset),
                .InputData(InputData),
                .WeightData(NeuronWeights),
                .BiasData(B1Memory[NeuronIndex]),
                .EnMult(EnMult),
                .EnAdd0(EnAdd0),
                .EnAdd1(EnAdd1),
                .EnActivation(EnActivation),
                .NeuronOut(NeuronResult)
            );

            assign HiddenData[NeuronIndex*DataWidth +: DataWidth] =
                NeuronResult;
        end
    endgenerate

endmodule
