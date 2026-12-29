`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// Structural output layer: coefficient storage plus one linear output neuron.
module ANNOutputLayer #(
    parameter DataWidth = 18,
    parameter FracWidth = 12,
    parameter HiddenCount = 10,
    parameter W2File = "build/demo/w2.hex",
    parameter B2File = "build/demo/b2.hex"
)
(clk,reset,HiddenData,EnMult,EnAdd0,EnAdd1,EnAdd2,EnOutput,ControlQ);

    input clk,reset,EnMult,EnAdd0,EnAdd1,EnAdd2,EnOutput;
    input [HiddenCount*DataWidth-1:0] HiddenData;
    output signed [DataWidth-1:0] ControlQ;

    (* ramstyle = "logic" *) reg signed [DataWidth-1:0] W2Memory [0:HiddenCount-1];
    (* ramstyle = "logic" *) reg signed [DataWidth-1:0] B2Memory [0:0];

    initial
    begin
        $readmemh(W2File,W2Memory);
        $readmemh(B2File,B2Memory);
    end

    wire [HiddenCount*DataWidth-1:0] OutputWeights;
    genvar WeightIndex;
    generate
        for(WeightIndex=0;WeightIndex<HiddenCount;WeightIndex=WeightIndex+1)
        begin:WeightConnections
            assign OutputWeights[WeightIndex*DataWidth +: DataWidth] =
                W2Memory[WeightIndex];
        end
    endgenerate

    ANNOutputNeuronLinear #(
        .DataWidth(DataWidth),
        .FracWidth(FracWidth),
        .InputCount(HiddenCount)
    ) LinearNeuron (
        .clk(clk),
        .reset(reset),
        .InputData(HiddenData),
        .WeightData(OutputWeights),
        .BiasData(B2Memory[0]),
        .EnMult(EnMult),
        .EnAdd0(EnAdd0),
        .EnAdd1(EnAdd1),
        .EnAdd2(EnAdd2),
        .EnOutput(EnOutput),
        .NeuronOut(ControlQ)
    );

endmodule
