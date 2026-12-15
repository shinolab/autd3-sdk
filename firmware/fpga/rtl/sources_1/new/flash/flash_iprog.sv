module flash_iprog (
    input var logic CLK,
    input var logic START,
    output var logic ICAP_CSIB,
    output var logic [32-1:0] ICAP_I
);
    localparam int unsigned NumWords = 8;

    logic [4-1:0] idx;

    logic active;

    logic csib;

    logic [32-1:0] data;

    initial begin
        idx = 4'd0;
        active = 1'b0;
        csib = 1'b1;
        data = 32'hFFFFFFFF;
    end

    always_comb ICAP_CSIB = csib;
    always_comb ICAP_I = data;

    function automatic logic [32-1:0] sequence_word(
        input var logic [4-1:0] i
    ) ;
        case (i)
            4'd0: return 32'hFFFFFFFF;
            4'd1: return 32'hAA995566;
            4'd2: return 32'h20000000;
            4'd3: return 32'h30020001;
            4'd4: return 32'h00000000;
            4'd5: return 32'h30008001;
            4'd6: return 32'h0000000F;
            4'd7: return 32'h20000000;
            default: return 32'h00000000;
        endcase
    endfunction

    function automatic logic [32-1:0] bit_swap(
        input var logic [32-1:0] w
    ) ;
        logic [32-1:0] s;
        for (int i = 0; i < 4; i++) begin
            for (int b = 0; b < 8; b++) begin
                s[i * 8 + b] = w[i * 8 + 7 - b];
            end
        end
        return s;
    endfunction

    always @ (posedge CLK) begin
        if (!active) begin
            csib <= 1'b1;
            idx <= 4'd0;
            if (START) begin
                active <= 1'b1;
            end
        end else begin
            csib <= 1'b0;
            data <= bit_swap(sequence_word(idx));
            idx <= idx + 4'd1;
            if (idx == 4'((NumWords - 1))) begin
                active <= 1'b0;
            end
        end
    end
endmodule
