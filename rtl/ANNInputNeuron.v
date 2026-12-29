`timescale 1ns / 1ps
// Diseno y desarrollo docente: Eng. Rosnnel Moncada.
// Uso academico con atribucion: conservar este reconocimiento.
// Si se modifica, identificar los cambios y su responsable.
// Edicion de simulacion 2026: condiciones de uso en LICENSE.

// Input neuron: a signed fixed-point feature register.
module ANNInputNeuron #(parameter DataWidth = 18)
(clk,reset,EnCapture,FeatureIn,FeatureOut);

    input clk,reset,EnCapture;
    input signed [DataWidth-1:0] FeatureIn;
    output reg signed [DataWidth-1:0] FeatureOut;

    always@(posedge clk or posedge reset)
    begin
        if(reset)
            FeatureOut <= 0;
        else if(EnCapture)
            FeatureOut <= FeatureIn;
    end

endmodule
