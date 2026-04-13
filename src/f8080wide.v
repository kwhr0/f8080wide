// 8080 CPU binary compatible soft core
// 32-bit instruction bus & 16-bit data bus
// Copyright 2026 © Yasuo Kuwahara

// MIT License

// not implemented: DAA, H flag

module f8080wide(clk, reset, pc_out, insn_in, adr_out, data_in, data_out,
	mw_l, mw_u, iord, iowr, intreq, intack);
input clk, reset, intreq;
input [31:0] insn_in;
input [15:0] data_in;
output [15:0] pc_out, adr_out, data_out;
output mw_l, mw_u, iord, iowr, intack;

reg [15:0] pc, sp;
reg [7:0] b, c, d, e, h, l, a, f;
reg iff, intack;

function [7:0] sel4x8;
	input [1:0] sel;
	input [31:0] a;
	begin
		case (sel)
			2'b00: sel4x8 = a[7:0];
			2'b01: sel4x8 = a[15:8];
			2'b10: sel4x8 = a[23:16];
			2'b11: sel4x8 = a[31:24];
		endcase
	end
endfunction

function [7:0] sel8x8;
	input [2:0] sel;
	input [63:0] a;
	begin
		case (sel)
			3'b000: sel8x8 = a[7:0];
			3'b001: sel8x8 = a[15:8];
			3'b010: sel8x8 = a[23:16];
			3'b011: sel8x8 = a[31:24];
			3'b100: sel8x8 = a[39:32];
			3'b101: sel8x8 = a[47:40];
			3'b110: sel8x8 = a[55:48];
			3'b111: sel8x8 = a[63:56];
		endcase
	end
endfunction

function [15:0] sel4x16;
	input [1:0] sel;
	input [63:0] a;
	begin
		case (sel)
			2'b00: sel4x16 = a[15:0];
			2'b01: sel4x16 = a[31:16];
			2'b10: sel4x16 = a[47:32];
			2'b11: sel4x16 = a[63:48];
		endcase
	end
endfunction

//
// DECODE
//

wire [7:0] p0 = sel4x8(pc[1:0], insn_in);
wire [7:0] pt = p0 & {8{ ~force_nop }};
wire halt = pt == 8'h76;
wire [7:0] o = pt | {8{ intack }}; // interrupt always RST 38H
wire [23:0] insn = {
	sel4x8(pc[1:0], { insn_in[15:0], insn_in[31:16] }),
	sel4x8(pc[1:0], { insn_in[7:0], insn_in[31:8] }),
	o
};

localparam ADD16 = 0;
localparam ARITH8CP = 1; // ARITH8,cp r|n
localparam CCF = 2;
localparam CPL = 3;
localparam EIDI = 4;
localparam EXDEHL = 5;
localparam EXSPHL = 6;
localparam INCDEC8 = 7;
localparam LDSSNN = 8; // ld ss,nn
localparam LOGIC = 9; // and,or,xor r|n
localparam PUSHPOP = 10;
localparam RA = 11; // rlca,rrca,rla,rra
localparam SCF = 12;
localparam I1MAX = 12;
//
localparam ADDADC8 = 13; // add|adc a,r|hl|n
localparam AND = 14;
localparam ARITH8 = 15; // add,adc,sub,sbc a,r|n neg
localparam CALL = 16;
localparam INAN = 17;
localparam INCDEC16 = 18;
localparam JP = 19;
localparam JPHL = 20;
localparam LAL8 = 21; // ld,add,adc,sub,sbc,and,xor,or,cp r|hl
localparam LDA_BC_A = 22; // ld a,(bc) / ld (bc),a
localparam LDA_DE_A = 23; // ld a,(de) / ld (de),a
localparam LDA_BCDENN = 24; // ld a,(bc|de|nn)
localparam LD_BCDENNA = 25; // ld (bc|de|nn),a
localparam LDHL_NN = 26; // ld hl,(nn)
localparam LDHL_NN_HL = 27; // ld (nn),hl|a / ld hl|a,(nn)
localparam LDMN = 28; // ld hl,n
localparam LDMR = 29; // ld hl,r
localparam LDRM = 30; // ld r,hl
localparam LDRN = 31; // ld r,n
localparam LDRR = 32; // ld r,r'
localparam LDSPHL = 33; // ld sp,hl
localparam LD_NNHL = 34; // ld (nn),hl
localparam OR = 35;
localparam OUTNA = 36;
localparam POP = 37;
localparam PUSH = 38;
localparam RET = 39;
localparam RST = 40;
localparam XOR = 41;
localparam IMAX = 41;
wire [IMAX:0] i;
assign i[LAL8] = ^o[7:6];
assign i[LDRR] = o[7:6] == 2'b01;
assign i[LDRM] = o[7:6] == 2'b01 & o[2:0] == 3'b110;
assign i[INCDEC8] = ~|o[7:6] & o[2:1] == 2'b10;
assign i[INCDEC16] = ~|o[7:6] & o[2:0] == 3'b011;
assign i[JP] = &o[7:6] & ^o[2:1] & ~o[0] | o == 8'hc3;
assign i[CALL] = &o[7:6] & o[2:0] == 3'b100 | o == 8'hcd;
assign i[RET] = &o[7:6] & ~|o[2:0] | o == 8'hc9;
assign i[LDRN] = ~|o[7:6] & o[2:0] == 3'b110;
assign i[RST] = &o[7:6] & &o[2:0];
assign i[LDSSNN] = ~|o[7:6] & o[3:0] == 4'b0001;
assign i[ADD16] = ~|o[7:6] & o[3:0] == 4'b1001;
assign i[PUSHPOP] = &o[7:6] & ~o[3] & o[1:0] == 2'b01;
assign i[PUSH] = i[PUSHPOP] & o[2];
assign i[POP] = i[PUSHPOP] & ~o[2];
assign i[LD_BCDENNA] = ~|o[7:6] & o[5:4] != 2'b10 & o[3:0] == 4'b0010;
assign i[LDA_BCDENN] = ~|o[7:6] & o[5:4] != 2'b10 & o[3:0] == 4'b1010;
assign i[ARITH8CP] = o[7:6] == 2'b10 & (~o[5] | &o[4:3]) |
	o[7:5] == 3'b110 & o[2:0] == 3'b110 |
	o == 8'hfe;
assign i[RA] = ~|o[7:5] & &o[2:0];
assign i[LDHL_NN_HL] = o[7:5] == 3'b001 & o[2:0] == 3'b010;
assign i[ARITH8] = o[7:5] == 3'b100 | o[7:5] == 3'b110 & o[2:0] == 3'b110;
assign i[LOGIC] = o[7:5] == 3'b101 & ~&o[4:3] |
	&o[7:5] & ~&o[4:3] & o[2:0] == 3'b110;
assign i[ADDADC8] = o[7:4] == 4'b1000 |
	o[7:4] == 4'b1100 & o[2:0] == 3'b110;
assign i[LDA_BC_A] = ~|o[7:4] & o[2:0] == 3'b010;
assign i[LDA_DE_A] = o[7:4] == 4'b0001 & o[2:0] == 3'b010;
assign i[EIDI] = &o[7:4] & o[2:0] == 3'b011;
assign i[LDMR] = o[7:3] == 5'b01110 & o[2:0] != 3'b110;
assign i[AND] = o[7:3] == 5'b10100 | o == 8'he6;
assign i[XOR] = o[7:3] == 5'b10101 | o == 8'hee;
assign i[OR] = o[7:3] == 5'b10110 | o == 8'hf6;
assign i[EXDEHL] = o == 8'heb;
assign i[LD_NNHL] = o == 8'h22;
assign i[LDHL_NN] = o == 8'h2a;
assign i[CPL] = o == 8'h2f;
assign i[LDMN] = o == 8'h36;
assign i[SCF] = o == 8'h37;
assign i[CCF] = o == 8'h3f;
assign i[OUTNA] = o == 8'hd3;
assign i[INAN] = o == 8'hdb;
assign i[EXSPHL] = o == 8'he3;
assign i[JPHL] = o == 8'he9;
assign i[LDSPHL] = o == 8'hf9;

// instruction byte count

wire b_prim2 = ~^o[7:6] & o[2:0] == 3'b110 |
	~|o[7:6] & |o[5:4] & ~|o[2:0] |
	o[7:4] == 4'b1101 & o[2:0] == 3'b011;
wire b_prim3 = ~|o[7:6] & o[3:0] == 4'b0001 |
	o[7:5] == 3'b001 & o[2:0] == 3'b010 |
	&o[7:6] & ^o[2:1] & ~o[0] |
	o[7:4] == 4'b1100 & (o[3:1] == 3'b001 | o[3:1] == 3'b110) & o[0];
wire [1:0] bytes = { b_prim2 | b_prim3, ~b_prim2 };

// state

wire dbl_state = i[EXSPHL] | i[INCDEC8] & o[5:3] == 3'b110;
reg state;
always @(posedge clk)
	if (reset | state) state <= 1'b0;
	else if (dbl_state) state <= 1'b1;
wire accept = ~(dbl_state & ~state) & ~exec_ret;

// PC

wire [3:0] cond = { fwd_f[7], fwd_f[2], fwd_f[0], fwd_f[6] };
wire cond_ok = cond[o[5:4]] ~^ o[3] | o[0];
wire exec_jp = i[JP] & cond_ok;
wire exec_call = i[CALL] & cond_ok;
wire exec_ret = i[RET] & cond_ok;
wire [15:0] nextpc_normal = pc + bytes;
reg exec_ret1;
always @(posedge clk)
	if (reset) exec_ret1 <= 0;
	else exec_ret1 <= exec_ret;
wire [15:0] nextpc_imm = i[RST] ? { insn[5:3], 3'b000 } : insn[23:8];
wire [15:0] nextpc_s = exec_ret1 ? data_in : nextpc_imm;
wire [15:0] nextpc = i[JPHL] ? { fwd_h, fwd_l } :
	exec_jp | exec_call | i[RST] | exec_ret1 ? nextpc_s : nextpc_normal;

wire stay = halt & ~intack;
reg active;
always @(posedge clk)
	if (reset) active <= 0;
	else active <= 1;
assign pc_out = active & ~stay & ~(dbl_state & ~state) ? nextpc : pc;
always @(posedge clk)
	if (reset) pc <= 16'h0;
	else pc <= pc_out;
assign force_nop = exec_ret1;

// address selector

wire sel_adr_sp = i[EXSPHL] | i[PUSHPOP] | i[CALL] | i[RST] | i[RET];
wire [1:0] sel_adr = { i[LDA_BC_A] | sel_adr_sp, i[LDA_DE_A] | sel_adr_sp };
wire [15:0] sp_adr = { fwd_sp[15:1] - (i[PUSH] | i[CALL] | i[RST]), fwd_sp[0] };
wire [15:0] adr_r = sel4x16(sel_adr,
	{ sp_adr, fwd_b, fwd_c, fwd_d, fwd_e, fwd_h, fwd_l });
assign adr_out = i[LDHL_NN_HL] | i[INAN] | i[OUTNA] ?
	{ i[INAN] | i[OUTNA] ? fwd_a : insn[23:16], insn[15:8] } : adr_r;

// write data (write only)

wire [7:0] wd_r8 = sel8x8(o[2:0] | {3{ ~i[LDMR] }},
	{ fwd_a, 8'h00, fwd_l, fwd_h, fwd_e, fwd_d, fwd_c, fwd_b });
wire [15:0] wd_spaf = i[PUSH] ? { fwd_a, fwd_f } : sp;
wire [15:0] wd_r16 = sel4x16(o[5:4],
	{ wd_spaf, fwd_h, fwd_l, fwd_d, fwd_e, fwd_b, fwd_c });
wire [15:0] wd16 = i[CALL] | i[RST] ?
	intack & ~halt ? pc : nextpc_normal : wd_r16;

wire mw_s0_u = ~state & (i[LD_NNHL] | i[PUSH] | exec_call | i[RST]);
wire mw_s0_l = ~state & (i[LDMR] | i[LDMN] | i[LD_BCDENNA]);
reg iord;
always @(posedge clk)
	if (reset) iord <= 1'b0;
	else iord <= ~state & i[INAN];
wire iowr_s0 = ~state & i[OUTNA];
wire [15:0] wd_s0 = { wd16[15:8],
	mw_s0_u ? wd16[7:0] : i[LDMN] ? insn[15:8] : wd_r8 };

//
// EXEC
//

reg [15:0] imm1;
reg [7:0] o1;
reg [I1MAX:0] i1;
reg dbl_state1;
always @(posedge clk) begin
	imm1 <= insn[23:8];
	i1 <= i[I1MAX:0];
	o1 <= o;
	dbl_state1 <= dbl_state;
end

// register input selector (8bit)

wire t_data = i[LDA_BCDENN] | i[LDHL_NN] | i[INAN];
wire [2:0] t_sel_alu_r = i[INCDEC8] | i[LAL8] ?
	i[INCDEC8] ? o[5:3] : o[2:0] :
	{ 2'b11, ~t_data };
reg [2:0] sel_alu_r;
always @(posedge clk)
	sel_alu_r <= t_sel_alu_r;
wire [7:0] alu_r = sel8x8(sel_alu_r, { a, data_in[7:0], l, h, e, d, c, b });

// register input selector (16bit)

wire sel_by54 = i[LDSSNN] | i[PUSHPOP] | i[ADD16] | i[INCDEC16];
reg [1:0] sel16;
always @(posedge clk)
	sel16 <= { ~sel_by54 | o[5], sel_by54 & o[4] };
wire [15:0] spaf = i1[PUSHPOP] ? { a, f } : sp;
wire [15:0] alu16_b = sel4x16(sel16, { spaf, h, l, d, e, b, c });

// imm. input selector

reg sel_i_sel;
always @(posedge clk)
	sel_i_sel <= ~^o[7:6] & o[2:0] == 3'b110;
wire [7:0] alu_b = sel_i_sel ? imm1[7:0] : alu_r;

// arith (8bit)

reg isadd8, add_a_valid, add_a_ff, withCy8, cy8_1;
always @(posedge clk) begin
	isadd8 <= i[INCDEC8] | i[ADDADC8];
	add_a_valid <= ~(i[CPL] | i[INCDEC8]);
	add_a_ff <= i[INCDEC8] & o[0];
	withCy8 <= i[ARITH8] & o[3];
	cy8_1 <= i[INCDEC8] & ~o[0];
end
wire [7:0] add_a = a & {8{ add_a_valid }} | {8{ add_a_ff }};
wire [7:0] add_b = alu_b ~^ {8{ isadd8 }};
wire add_c = (withCy8 & f[0] ~^ isadd8) & ~i1[CPL] | cy8_1;
wire [8:0] add_y = add_a + add_b + add_c;

// arith (16bit)

reg add16_a_ffff, cy16_1;
always @(posedge clk) begin
	add16_a_ffff <= i[INCDEC16] & o[3];
	cy16_1 <= i[INCDEC16] & ~o[3];
end
wire [15:0] hl_alu = { h, l };
wire [15:0] add16_a = hl_alu & {16{ i1[ADD16] }} | {16{ add16_a_ffff }};
wire [16:0] add16_y = add16_a + alu16_b + cy16_1;

// logic

reg [1:0] sel_logic;
reg [7:0] logic_m;
always @(posedge clk) begin
	sel_logic <= { i[XOR] | i[OR] , i[XOR] | i[AND] };
	logic_m <= 8'h01 << o[5:3] ^ {8{ o[7:6] == 2'b10 }};
end
wire [7:0] logic_y = sel4x8(sel_logic,
	{ a ^ alu_b, a | alu_b, a & alu_b, alu_b });

// ALU sel (8bit)

reg t_arith, t_left;
always @(posedge clk) begin
	t_arith <= i[ARITH8CP] | i[INCDEC8] | i[CPL];
	t_left <= i[RA] & ~o[3];
end
wire [7:0] alu_y = i1[RA] ?
	t_left ? { alu_r[6:0], o1[4] ? f[0] : alu_r[7] } :
		{ o1[4] ? f[0] : alu_r[0], alu_r[7:1] } :
	t_arith ? add_y[7:0] : logic_y;
assign alu_y_is0 = ~|alu_y;

// ALU sel (16bit)

reg sel_data16;
always @(posedge clk)
	sel_data16 <= i[LDHL_NN] | i[PUSHPOP] | i[EXSPHL];
wire [15:0] alu16_y = i1[LDSSNN] ? imm1 : sel_data16 ? data_in : add16_y[15:0];
wire alu16_y_is0 = ~|alu16_y;

// write data (after read)

reg sel_alu16, t_mw_s1_l;
always @(posedge clk) begin
	sel_alu16 <= i[LDHL_NN] | i[LD_NNHL] | i[LDSSNN] | i[LDSPHL] |
		i[EXSPHL] | i[PUSHPOP] | i[ADD16] | i[INCDEC16];
	t_mw_s1_l <= dbl_state;
end
wire mw_s1_l = state & t_mw_s1_l;
wire mw_s1_u = state & i1[EXSPHL];
wire [7:0] wd_s1_l = sel_alu16 ? alu16_y[7:0] : alu_y;
wire [15:0] wd_s1 = { alu16_y[15:8], wd_s1_l };
assign mw_u = mw_s0_u | mw_s1_u;
assign mw_l = mw_s0_l | mw_s1_l | mw_s0_u | mw_s1_u;
assign iowr = iowr_s0;
assign data_out = i1[EXSPHL] & state ? hl_alu : mw_s1_l | mw_s1_u ? wd_s1 : wd_s0;

//
// UPDATE
//

wire load8 = i[LDRR] | i[LDRN] | i[INCDEC8];
wire [2:0] sel_load = o[5:3];
wire t_load16 = i[LDSSNN] | i[INCDEC16];
wire load16 = t_load16 | i[POP];
wire loadaf = i[POP] & &o[5:4];
wire load_hl = i[LDHL_NN] | i[ADD16] | i[EXSPHL] & ~state;
reg load16_1, loadaf1, load16_hl1;
always @(posedge clk) begin
	load16_1 <= load16;
	loadaf1 <= loadaf;
	load16_hl1 <= load16 | load_hl;
end
wire ren = ~dbl_state1 | state;

// A register

reg load_a1;
always @(posedge clk)
	load_a1 <= i[LDA_BCDENN] | i[ARITH8] |
		i[LOGIC] | i[RA] | i[CPL] | i[INAN] |
		load8 & &sel_load | loadaf;
wire [7:0] fwd_a = load_a1 ? load16_1 ? alu16_y[15:8] : alu_y : a;
always @(posedge clk)
	if (reset) a <= 8'hff;
	else if (ren & load_a1) a <= fwd_a;

// B register

reg load_b1;
always @(posedge clk)
	load_b1 <= load8 & sel_load == 3'b000 | load16 & o[5:4] == 2'b00;
wire [7:0] fwd_b = load_b1 ? load16_1 ? alu16_y[15:8] : alu_y : b;
always @(posedge clk)
	if (reset) b <= 8'h00;
	else if (ren & load_b1) b <= fwd_b;

// C register

reg load_c1;
always @(posedge clk)
	load_c1 <= load8 & sel_load == 3'b001 | load16 & o[5:4] == 2'b00;
wire [7:0] fwd_c = load_c1 ? load16_1 ? alu16_y[7:0] : alu_y : c;
always @(posedge clk)
	if (reset) c <= 8'h00;
	else if (ren & load_c1) c <= fwd_c;

// D register

reg load_d1;
always @(posedge clk)
	load_d1 <= i[EXDEHL] |
		load8 & sel_load == 3'b010 | load16 & o[5:4] == 2'b01;
wire [7:0] fwd_d = load_d1 ?
	i1[EXDEHL] ? h : load16_1 ? alu16_y[15:8] : alu_y : d;
always @(posedge clk)
	if (reset) d <= 8'h00;
	else if (ren & load_d1) d <= fwd_d;

// E register

reg load_e1;
always @(posedge clk)
	load_e1 <= i[EXDEHL] |
		load8 & sel_load == 3'b011 | load16 & o[5:4] == 2'b01;
wire [7:0] fwd_e = load_e1 ?
	i1[EXDEHL] ? l : load16_1 ? alu16_y[7:0] : alu_y : e;
always @(posedge clk)
	if (reset) e <= 8'h00;
	else if (ren & load_e1) e <= fwd_e;

// H register

reg load_h1;
always @(posedge clk)
	load_h1 <= i[EXDEHL] |
		load_hl | load8 & sel_load == 3'b100 | load16 & o[5:4] == 2'b10;
wire [7:0] fwd_ht = i1[EXDEHL] ? d : load16_hl1 ? alu16_y[15:8] : alu_y;
wire [7:0] fwd_h = load_h1 ? fwd_ht : h;
always @(posedge clk)
	if (reset) h <= 8'h00;
	else if (ren & load_h1) h <= fwd_h;

// L register

reg load_l1;
always @(posedge clk)
	load_l1 <= i[EXDEHL] |
		load_hl | load8 & sel_load == 3'b101 | load16 & o[5:4] == 2'b10;
wire [7:0] fwd_lt = i1[EXDEHL] ? e : load16_hl1 ? alu16_y[7:0] : alu_y;
wire [7:0] fwd_l = load_l1 ? fwd_lt : l;
always @(posedge clk)
	if (reset) l <= 8'h00;
	else if (ren & load_l1) l <= fwd_l;

// SP register

wire sp_addsub = exec_call | i[RST] | exec_ret | i[PUSHPOP];
reg load_sp1, sp_addsub1;
always @(posedge clk) begin
	load_sp1 <= t_load16 & &o[5:4] | i[LDSPHL] | sp_addsub;
	sp_addsub1 <= sp_addsub;
end
wire [15:0] fwd_sp = load_sp1 ? sp_addsub1 ?
	{ sp[15:1] + { {14{ o1[2] }}, 1'b1 }, sp[0] } : alu16_y : sp;
always @(posedge clk)
	if (reset) sp <= 16'hffff;
	else if (ren & load_sp1) sp <= fwd_sp;

// F register

reg f_zs1;
always @(posedge clk)
	f_zs1 <= i[ARITH8CP] | i[INCDEC8] | i[LOGIC];

wire t_c = i1[ARITH8CP] & (isadd8 ~^ add_y[8]) |
	i1[ADD16] & add16_y[16] |
	i1[RA] & (o1[3] ? alu_r[0] : alu_r[7]) |
	i1[CCF] & ~f[0] |
	i1[SCF];
wire t_p = i1[LOGIC] & ~^alu_y;
wire t_z = f_zs1 & alu_y_is0;
wire t_s = f_zs1 & alu_y[7];

wire f_all = i[ARITH8CP] | i[LOGIC];
wire f_szhpn = i[INCDEC8] & ~state;
reg update_c, update_psz;
always @(posedge clk) begin
	update_c <= f_all | i[ADD16] | i[RA] | i[CCF] | i[SCF];
	update_psz <= f_all | f_szhpn;
end

wire [7:0] fwd_f = loadaf1 ? alu16_y[7:0] : {
	update_psz ? t_s : f[7],
	update_psz ? t_z : f[6],
	f[5],
	f[4],
	f[3],
	update_psz ? t_p : f[2],
	f[1],
	update_c ? t_c : f[0]
};
always @(posedge clk)
	if (reset) f <= 8'hff;
	else if (ren) f <= fwd_f;

// INT

always @(posedge clk)
	if (reset) iff <= 1'b0;
	else if (intreq & iff & accept) iff <= 1'b0;
	else if (i1[EIDI]) iff <= o1[3];

always @(posedge clk)
	if (reset | intack) intack <= 1'b0;
	else if (intreq & iff & accept) intack <= 1'b1;

wire [15:0] bc = { fwd_b, fwd_c }, de = { fwd_d, fwd_e }, hl = { fwd_h, fwd_l };
initial $monitor("%04x %x %02x %04x %04x %04x %02x %02x  %x%xM %04x %04x %04x",
	pc, force_nop, o, bc, de, hl, fwd_a, fwd_f,  mw_u, mw_l, adr_out, data_out, data_in);
endmodule
