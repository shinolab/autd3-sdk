module sub57_57_model (
    input var logic CLK,
    input var logic [57-1:0] A,
    input var logic [57-1:0] B,
    output var logic [58-1:0] S
);
    logic [58-1:0] s [5];

    always_comb S = s[4];

    always_ff @ (posedge CLK) begin
        s[0] <= {1'b0, A} - {1'b0, B};
        for (int i = 1; i < 5; i++) begin
            s[i] <= s[i - 1];
        end
    end
endmodule
