`timescale 1ns / 1ps


module ascii_decoder (
    //input            clk,
    //input            rst,
    input            enable,
    input      [7:0] ascii,
    output reg       pop,
    output reg       run_stop,
    output reg       clear,
    output reg       mode
    //output reg [3:0] bin,
    //output status
);

    always @(*) begin
        pop       = 1'b0;
        run_stop  = 1'b0;
        clear     = 1'b0;
        mode      = 1'b0;
        if (enable) begin
            pop = 1'b1;
            case (ascii)
                "R", "r": run_stop = 1'b1;
                "C", "c": clear = 1'b1;
                "U", "u": mode = 1'b1;
                //8'h73, 8'h53:
            endcase
        end
    end
endmodule

                //8'h30:        bin = 4'h0;
                //8'h31:        bin = 4'h1;
                //8'h32:        bin = 4'h2;
                //8'h33:        bin = 4'h3;
                //8'h34:        bin = 4'h4;
                //8'h35:        bin = 4'h5;
                //8'h36:        bin = 4'h6;
                //8'h37:        bin = 4'h7;
                //8'h38:        bin = 4'h8;
                //8'h39:        bin = 4'h9;
                //8'h41, 8'h61: bin = 4'ha;  //A
                //8'h42, 8'h62: bin = 4'hb;  //B
                //8'h43, 8'h63: bin = 4'hc;  //C
                //8'h44, 8'h64: bin = 4'hd;  //D
                //8'h45, 8'h65: bin = 4'he;  //E
                //8'h46, 8'h66: bin = 4'hf;  //F

//        if (ascii_data_reg >= 8'h30 && ascii_data_reg <= 8'h39) begin
//            hex_data = ascii_data_reg - 8'h30;
//        end else if (ascii_data_reg >= 8'h41 && ascii_data_reg <= 8'h46) begin
//            hex_data = ascii_data_reg - 8'h41 + 10;  //대문자
//        end else if (ascii_data_reg >= 8'h61 && ascii_data_reg <= 8'h66) begin
//            hex_data = ascii_data_reg - 8'h61 + 10;  //소문자
//        end
