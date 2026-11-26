# exc handler for bkpt(9), ovf(12), trap (13)
# print addr, code and asks to enter again, then skip the bad instruction
# code is left in $k1 so main knows what happend
.kdata
save_at: .word 0
save_v0: .word 0
save_a0: .word 0
addr_txt: .asciiz "Exception caused by instruction at address: "
code_txt: .asciiz "\nException code = "
again_txt: .asciiz "\nEnter the value again.\n"
other_txt: .asciiz "\nUNHANDLED EXCEPTION, stopping\n"

.ktext 0x80000180
  move $k0, $at   # $k0 = $at, la needs $at
  la $k1, save_at    # &save_at
  sw $k0, 0($k1)  # save $at
  sw $v0, save_v0  # save $v0
  sw $a0, save_a0 # save $a0
  mfc0 $k1, $13  # cause
  srl $k1, $k1, 2   # >> 2
  andi $k1, $k1, 0x1f  # $k1 = exc code
  la $a0, addr_txt  # line 1
  li $v0, 4  # print str
  syscall
  mfc0 $a0, $14    # epc
  li $v0, 34    # print hex
  syscall
  la $a0, code_txt    # line 2
  li $v0, 4    # print str
  syscall
  move $a0, $k1  # exc code
  li $v0, 1 # print int
  syscall
  li $k0, 9   # BKPT
  beq $k1, $k0, known    # ok
  li $k0, 12  # OVF
  beq $k1, $k0, known  # ok
  li $k0, 13    # TRAP
  beq $k1, $k0, known    # ok
  la $a0, other_txt # anything else
  li $v0, 4    # print str
  syscall
  li $v0, 10   # exit
  syscall

known:
  la $a0, again_txt    # line 3
  li $v0, 4   # print str
  syscall
  mtc0 $zero, $8  # clear vaddr
  mfc0 $k0, $14 # epc
  addiu $k0, $k0, 4    # epc + 4
  mtc0 $k0, $14   # skip bad instruction
  lw $v0, save_v0    # restore $v0
  lw $a0, save_a0   # restore $a0
  lw $at, save_at  # restore $at last
  eret  # back to main
