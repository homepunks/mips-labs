.eqv MMIO 0xffff0000
.eqv BUF_CAP 255

.data
intro_txt: .asciiz "This program calculates (A+B)/C.\n"
a_txt: .asciiz "Enter A (positive integer or zero): "
b_txt: .asciiz "Enter B (positive integer or zero): "
c_txt: .asciiz "Enter C (positive integer or zero): "
nan_txt: .asciiz "Only digits 0-9 are allowed [try again]\n"
big_txt: .asciiz "Value is bigger than 2147483647 [try again]\n"
long_txt: .asciiz "Input is too long [try again]\n"
ovf_txt: .asciiz "Entered values for A and B result in an arithmetic overflow.\n"
zero_txt: .asciiz "C can't be zero (division by zero) [try again]\n"
check_txt: .asciiz "Check result in MARS terminal window.\n"
res_txt: .asciiz "Result: "
buffer: .space 256

.text
# $s0 $s1 $s2 are the ABC, $s3 is A+B
# $k1 gets the exc code from the handler (0 if nothing happend)
master:
  la $a0, intro_txt   # intro
  jal put_str    # to display

# ask A and B, back here if A+B overflows
ask_a:
  la $a0, a_txt # A prompt
  jal read_uint    # $v0 = A
  move $s0, $v0   # A
  la $a0, b_txt  # B prompt
  jal read_uint # $v0 = B
  move $s1, $v0    # B
  move $k1, $zero # no exc yet
  add $s3, $s0, $s1  # A + B, OVF (12) here
  bnez $k1, ab_overflow # handler skipped add

# ask C, back here if C is 0
ask_c:
  la $a0, c_txt    # C prompt
  jal read_uint   # $v0 = C
  move $s2, $v0  # C
  move $k1, $zero   # no exc yet
  teq $s2, $zero # C == 0 -> TRAP (13)
  bnez $k1, c_zero  # handler caught it
  mtc1 $s3, $f0  # A+B
  cvt.d.w $f0, $f0    # (double) A+B
  mtc1 $s2, $f2    # C
  cvt.d.w $f2, $f2  # (double) C
  div.d $f12, $f0, $f2 # $f12 = (A+B) / C
  la $a0, check_txt # see console msg
  jal put_str  # to display
  la $a0, res_txt # "Result: "
  li $v0, 4  # print str
  syscall
  li $v0, 3    # print double $f12
  syscall
  li $a0, 10   # '\n'
  li $v0, 11  # print char
  syscall
  li $v0, 10    # exit
  syscall

ab_overflow:
  la $a0, ovf_txt   # overflow msg
  jal put_str  # to display
  j ask_a # A and B again

c_zero:
  la $a0, zero_txt # C = 0 msg
  jal put_str   # to display
  j ask_c  # only C again

# $a0 prompt <=> $v0 value
# prompt, read line, parse and repeat till its a valid uint
# $s0 prompt
read_uint:
  addiu $sp, $sp, -8    # 2 words
  sw $ra, 4($sp)   # $ra
  sw $s0, 0($sp)  # $s0
  move $s0, $a0    # prompt

# one try per pass
uint_loop:
  move $a0, $s0   # prompt
  jal put_str    # to display
  la $a0, buffer  # buf
  jal read_line    # $v0 len, $v1 too long
  bnez $v1, uint_long # buf full
  la $a0, buffer   # buf
  move $a1, $v0 # len
  jal parse_uint # $v0 value, $v1 ec
  beqz $v1, uint_done # ec 0 = ok
  li $t0, 1  # ec 1 = not a number
  beq $v1, $t0, uint_nan  # bad chars
  la $a0, big_txt  # ec 2 = too big
  jal put_str # to display
  j uint_loop    # again

uint_long:
  la $a0, long_txt    # too long msg
  jal put_str  # to display
  j uint_loop # again

uint_nan:
  la $a0, nan_txt    # digits only msg
  jal put_str   # to display
  j uint_loop  # again

uint_done:
  lw $ra, 4($sp)    # $ra
  lw $s0, 0($sp)   # $s0
  addiu $sp, $sp, 8 # pop
  jr $ra # $v0 = value

# $a0 buf, $a1 len <=> $v0 value, $v1 ec (0 ok, 1 not a number, 2 too big)
# check chars first then build the number
# too big is caught by exc's: mulo has a break inside (bkpt9) and add can ovf(12)
parse_uint:
  move $v0, $zero # value = 0
  li $v1, 1  # ec 1 by default
  beqz $a1, parse_done    # empty
  move $t0, $a0    # cur
  addu $t1, $a0, $a1    # end

# all chars must be '0'..'9'
check_loop:
  lbu $t2, 0($t0)    # c
  blt $t2, '0', parse_done    # c < '0'
  bgt $t2, '9', parse_done   # c > '9'
  addiu $t0, $t0, 1   # cur++
  bne $t0, $t1, check_loop # till end
  move $v1, $zero   # ec 0
  move $t0, $a0    # cur = buf
  li $t3, 10    # base

# value = value*10 + d, leading zeros stay 0
digit_loop:
  lbu $t2, 0($t0)    # c
  addiu $t2, $t2, -48   # d = c - '0'
  move $k1, $zero  # no exc yet
  mulo $v0, $v0, $t3    # value * 10, BKPT on overflow
  bnez $k1, parse_big    # too big
  add $v0, $v0, $t2 # + d, OVF past max int
  bnez $k1, parse_big  # too big
  addiu $t0, $t0, 1   # cur++
  bne $t0, $t1, digit_loop # till end
  jr $ra  # ec 0

parse_big:
  li $v1, 2    # ec 2
parse_done:
  jr $ra    # ret

# $a0 buf <=> $v0 len, $v1 1 if line didnt fit
# read keys till enter and echo the line on display after
# $s0 buf, $s1 len, $s2 full flag
read_line:
  addiu $sp, $sp, -16    # 4 words
  sw $ra, 12($sp)   # $ra
  sw $s0, 8($sp) # $s0
  sw $s1, 4($sp)    # $s1
  sw $s2, 0($sp)   # $s2
  move $s0, $a0 # buf
  move $s1, $zero  # len = 0
  move $s2, $zero # not full

# one key per pass, extra keys get dropped
line_loop:
  jal get_char # $v0 = key
  li $t0, 10  # '\n'
  beq $v0, $t0, line_end # enter
  bge $s1, BUF_CAP, line_full # no room
  addu $t1, $s0, $s1   # buf + len
  sb $v0, 0($t1)  # store key
  addiu $s1, $s1, 1    # len++
  j line_loop # next

line_full:
  li $s2, 1  # full
  j line_loop   # eat till enter

line_end:
  addu $t1, $s0, $s1 # buf + len
  sb $zero, 0($t1)  # nul
  move $a0, $s0  # buf
  jal put_str   # echo
  li $a0, 10 # '\n'
  jal put_char  # to display
  move $v0, $s1  # len
  move $v1, $s2 # full flag
  lw $ra, 12($sp)  # $ra
  lw $s0, 8($sp)    # $s0
  lw $s1, 4($sp)   # $s1
  lw $s2, 0($sp)  # $s2
  addiu $sp, $sp, 16 # pop
  jr $ra    # ret

# $a0 str
# print str on display
# $s0 cur
put_str:
  addiu $sp, $sp, -8   # 2 words
  sw $ra, 4($sp)  # $ra
  sw $s0, 0($sp) # $s0
  move $s0, $a0   # cur

# char by char till nul
str_loop:
  lbu $a0, 0($s0)    # c
  beqz $a0, str_done  # nul
  jal put_char   # to display
  addiu $s0, $s0, 1   # cur++
  j str_loop   # next

str_done:
  lw $ra, 4($sp)  # $ra
  lw $s0, 0($sp) # $s0
  addiu $sp, $sp, 8   # pop
  jr $ra   # ret

# $a0 char
# polls transmitter ready bit then writes to display
put_char:
  li $t0, MMIO    # 0xffff0000
tx_wait: # spin till ready
  lw $t1, 8($t0) # tx control
  andi $t1, $t1, 1  # ready bit
  beqz $t1, tx_wait  # not ready
  sw $a0, 12($t0)   # tx data
  jr $ra # ret

# <=> $v0 char
# polls receiver ready bit then reads keyboard
get_char:
  li $t0, MMIO  # 0xffff0000
rx_wait: # spin till key
  lw $t1, 0($t0)   # rx control
  andi $t1, $t1, 1    # ready bit
  beqz $t1, rx_wait    # no key
  lw $v0, 4($t0)    # rx data
  jr $ra   # ret
