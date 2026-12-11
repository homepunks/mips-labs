# CSCI 231 - Lab 10: Cache Locality and Conflicts
# Student starter. Implement only the three TODO kernels at the bottom.
# Disable the previous lab's automatic exception handler before assembling.
# Use GUI breakpoints at cache_begin and cache_end; do not insert 'break'.
#
# TEST_MODE: 1=row sum; 2=column sum; 3=conflicting pair; 4=padded pair.
# Experiment R4 reuses TEST_MODE 3 with a 2-way cache; all other runs use direct.
.eqv TEST_MODE 1
.eqv MATRIX_N 32
.eqv PAIR_REPEATS 32

.data 0x10010000
.align 4
matrix:      .space 4096          # 1024 words, 16-byte-aligned

.align 4
conflict_a:  .word 7
             .space 252
conflict_b:  .word 11             # Exactly 256 bytes after conflict_a

.align 4
padded_a:    .word 7
             .space 268
padded_b:    .word 11             # Exactly 272 bytes after padded_a

msg_result:  .asciiz "Checksum: "
msg_expect:  .asciiz "\nExpected: "
msg_pass:    .asciiz "\nPASS\n"
msg_fail:    .asciiz "\nFAIL - implement/check the selected kernel.\n"
msg_mode:    .asciiz "TEST_MODE must be 1, 2, 3 or 4.\n"

.text
# Initialization: outside the measured region.
    la    $t0 matrix             	# Current destination word
    move  $t1 $zero              	# Value/index k = 0
    li    $t2 1024               	# Number of words to initialize
init_matrix:
    sw    $t1 0($t0)             	# matrix[k] = k = 32*i + j
    addiu $t0 $t0 4             	# Next word
    addiu $t1 $t1 1             	# Next index/value
    addiu $t2 $t2 -1            	# One fewer word remains
    bnez  $t2 init_matrix        	# Initialize all 1024 elements

    li    $t0 TEST_MODE          	# Select one workload before measuring
    beq   $t0 1 prepare_rows    	# Mode 1: row-major traversal
    beq   $t0 2 prepare_columns 	# Mode 2: column-major traversal
    beq   $t0 3 prepare_conflict	# Mode 3: equal cache indices
    beq   $t0 4 prepare_padding 	# Mode 4: software layout change
    la    $a0 msg_mode           	# Invalid selector: do not measure
    li    $v0 4
    syscall
    li    $a0 1
    li    $v0 17
    syscall

prepare_rows:
    la    $a0 matrix             	# First argument: matrix base
    li    $a1 MATRIX_N           	# Second argument: square dimension
    la    $t9 sum_rows           	# Selected kernel address
    li    $s7 523776             	# Expected sum of 0..1023
    j     cache_begin            	# Enter common measurement boundary

prepare_columns:
    la    $a0 matrix
    li    $a1 MATRIX_N
    la    $t9 sum_columns
    li    $s7 523776
    j     cache_begin

prepare_conflict:
    la    $a0 conflict_a         	# First repeatedly read word
    la    $a1 conflict_b         	# Second repeatedly read word
    li    $a2 PAIR_REPEATS       	# 32 iterations, 64 loads total
    la    $t9 probe_pair
    li    $s7 576                	# 32*(7+11)
    j     cache_begin

prepare_padding:
    la    $a0 padded_a           	# Values unchanged; spacing changed
    la    $a1 padded_b
    li    $a2 PAIR_REPEATS
    la    $t9 probe_pair         	# Reuse exactly the same kernel
    li    $s7 576

# SET GUI BREAKPOINT HERE. At this point initialization/setup are complete.
# Connect/configure/reset Data Cache Simulator while stopped here.
cache_begin:
    jalr  $t9                    	# Execute the chosen leaf kernel

# SET GUI BREAKPOINT HERE. Record counters BEFORE executing this instruction.
# $v0 must contain the checksum. Disconnect the cache tool before continuing.
cache_end:
    move  $s6 $v0               	# Preserve returned checksum for printing
    la    $a0 msg_result         	# Output is outside the measurement
    li    $v0 4
    syscall
    move  $a0 $s6
    li    $v0 1
    syscall
    la    $a0 msg_expect
    li    $v0 4
    syscall
    move  $a0 $s7
    li    $v0 1
    syscall
    bne   $s6 $s7 checksum_fail 	# Both traversal modes must be correct
    la    $a0 msg_pass
    j     finish

checksum_fail:
    la    $a0 msg_fail
finish:
    li    $v0 4
    syscall
    li    $v0 10                	# Normal termination
    syscall

# ======================================================================
# STUDENT KERNELS: use only $a*, $v*, $t* and, if needed, HI/LO.
# Do not use $s*, the stack, syscalls, jal/jalr or extra data memory.
# Each matrix kernel loads each matrix word exactly once, in the set order.
# probe_pair performs two lw instructions on every iteration, A then B.
# Add meaningful comments to the instructions you write.
# ======================================================================

# TODO_ROWS_BEGIN
# Input: $a0=matrix base, $a1=N (32). Return: $v0=sum.
# Required order: outer loop i=0..N-1, inner loop j=0..N-1.
sum_rows:
  move $v0, $zero # sum 2 be returned
  mul $t0, $a1, $a1 # n *n
  move $t1, $a0 # base ptr
loop_rows:
  lw $t2, 0($t1) # load from ptr
  addu $v0, $v0, $t2 # add to sum
  addiu $t1, $t1, 4 # advance ptr
  addiu $t0, $t0, -1 # 1 less summation needed
  bnez $t0, loop_rows # loop until all done
  jr $ra 
# TODO_ROWS_END

# TODO_COLUMNS_BEGIN
# Input: $a0=matrix base, $a1=N (32). Return: $v0=sum.
# Required order: outer loop j=0..N-1, inner loop i=0..N-1.
sum_columns:
  move $v0, $zero # sum 2 be returned
  sll $t5, $a1, 2 # 4 * n
  move $t0, $a1 # cols left
  move $t1, $a0 # a[0][0]
loop_cols:
  addu $t2, $t1, $zero # walking ptr
  addu $t3, $a1, $zero # rows left in col
loop_col_row:
  lw $t4, ($t2) #load a[i][j]
  addu $v0, $v0, $t4 # sum
  addu $t2, $t2, $t5 # one row down
  addiu $t3, $t3, -1 # one less row left
  bnez $t3, loop_col_row # loop
  addiu $t1, $t1, 4 # to the next col
  addiu $t0, $t0, -1 # one less col left
  bnez $t0, loop_cols # satrt next column
  jr $ra
# TODO_COLUMNS_END

# TODO_PAIR_BEGIN
# Input: $a0=word A, $a1=word B, $a2=repetitions (32).
# Return: $v0=sum of all 64 values read.
probe_pair:
  move $v0, $zero # returned sum
  move $t0, $a2 # how many repeats are left
loop_pair:
  lw $t1, ($a0) # load first addr
  addu $v0, $v0, $t1 # add to sum
  lw $t2, 0($a1) #load second addr
  addu $v0, $v0, $t2 # add to sum too!
  addiu $t0, $t0, -1 # fewer repeats left
  bnez $t0, loop_pair # loop until done
  jr $ra
# TODO_PAIR_END
