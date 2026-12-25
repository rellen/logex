module

public import Lynx
public import Elixir.Logex.IntegerLawsTest

@[expose] public section
open Lynx Lynx.Term.Bitstring
namespace Elixir.Logex.IntegerLawsTest
theorem low_bits (v : Int) (w : Nat) :
    integerBits v w Bool.false = integerBits ((v % 2 ^ w).toNat : Nat) w Bool.false := by
  have pos : (0 : Int) < 2 ^ w := Int.pow_pos (by decide)
  rw [Int.toNat_of_nonneg (Int.emod_nonneg _ (by omega))]
  simp only [integerBits, Bool.false_eq_true, ↓reduceIte]
  apply List.map_congr_left
  intro i mem
  have lt : i < w := List.mem_range.mp mem
  generalize hk : w - 1 - i = k
  obtain ⟨d, rfl⟩ : ∃ d, w = k + 1 + d := ⟨w - 1 - k, by omega⟩
  have split := Int.emod_add_mul_ediv v (2 ^ (k + 1 + d))
  generalize v % 2 ^ (k + 1 + d) = r at split ⊢
  generalize v / 2 ^ (k + 1 + d) = q at split
  subst split
  rw [Int.shiftRight_eq_div_pow, Int.shiftRight_eq_div_pow]
  have : (2 : Int) ^ (k + 1 + d) * q = ((2 ^ k : Nat) : Int) * (2 * (2 ^ d * q)) := by
    simp [Int.pow_add]; ac_rfl
  rw [this, Int.add_mul_ediv_left _ _ (by have := Nat.pow_pos (n := k) (show 0 < 2 by decide); omega)]
  simp
theorem segment (v : Int) (w : Nat) (signed : Bool) (pos : 0 < w) :
    matchInteger (ofBits (integerBits v w Bool.false)) (.integer w) 1 signed Bool.false =
      some (.integer (if signed ∧ 2 ^ (w - 1) ≤ v % 2 ^ w then v % 2 ^ w - 2 ^ w else v % 2 ^ w), ofBits []) := by
  have p : (0 : Int) < 2 ^ w := Int.pow_pos (by decide)
  have nonneg := Int.emod_nonneg v (show (2 : Int) ^ w ≠ 0 by omega)
  have lt := Int.emod_lt_of_pos v p
  rw [low_bits]
  obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le nonneg
  rw [hr] at lt ⊢
  have small : r < 2 ^ w := by exact_mod_cast lt
  have cast : ((2 : Int) ^ (w - 1) ≤ (r : Int)) ↔ 2 ^ (w - 1) ≤ r := by
    rw [← Int.ofNat_le]; simp
  simp only [matchInteger, ofBits, pack_toBits]
  simp [List.take_of_length_le, decodeInteger_integerBits, List.drop_of_length_le,
    Nat.mod_eq_of_lt small, cast, pos]
theorem low_signed (v : Int) (w : Nat) (pos : 0 < w) :
    Elixir.Logex.Wrap.«low/3» (.atom "signed") (.integer w) (.integer v) =
      .ok (.integer (if 2 ^ (w - 1) ≤ v % 2 ^ w then v % 2 ^ w - 2 ^ w else v % 2 ^ w)) := by
  simp [Elixir.Logex.Wrap.«low/3», integerSegment_bits, segment v w Bool.true pos,
    matchEnd_bits]
theorem low_unsigned (v : Int) (w : Nat) (pos : 0 < w) :
    Elixir.Logex.Wrap.«low/3» (.atom "unsigned") (.integer w) (.integer v) =
      .ok (.integer (v % 2 ^ w)) := by
  simp [Elixir.Logex.Wrap.«low/3», integerSegment_bits, segment v w Bool.false pos,
    matchEnd_bits]
macro "closing " low:term ", " a:term ", " b:term : tactic => `(tactic| (
  have low := $low
  simp at low
  by_cases a : $a <;> by_cases b : $b <;>
    simp [«wrap:ensures/2», «limits/1», «wraps?/3», Elixir.Logex.Wrap.«wrapped/2», a, b, low]
  all_goals
    refine ⟨by (try split) <;> omega, by (try split) <;> omega,
      Int.tmod_eq_zero_of_dvd (by (try split) <;> omega), ?_⟩
    rw [ite_eq_right (by (try split) <;> omega)]
    simp [Erlang.erlang.«=:=/2»]))
set_option hygiene false in
theorem T (type value : Term) (requires : «wrap:requires/2» type value = .ok Term.true) :
    «wrap:ensures/2» type value = .ok Term.true := by
  cases value <;> simp [«wrap:requires/2»] at requires
  rename_i v
  unfold «limits/1» at requires
  split at requires
  case h_9 => simp [Erlang.erlang.«=/=/2»] at requires
  case h_1 => closing low_signed v 8 (by decide), -128 ≤ v, v ≤ 127
  case h_2 => closing low_signed v 16 (by decide), -32768 ≤ v, v ≤ 32767
  case h_3 => closing low_signed v 32 (by decide), -2147483648 ≤ v, v ≤ 2147483647
  case h_4 => closing low_signed v 64 (by decide), -9223372036854775808 ≤ v, v ≤ 9223372036854775807
  case h_5 => closing low_unsigned v 8 (by decide), 0 ≤ v, v ≤ 255
  case h_6 => closing low_unsigned v 16 (by decide), 0 ≤ v, v ≤ 65535
  case h_7 => closing low_unsigned v 32 (by decide), 0 ≤ v, v ≤ 4294967295
  case h_8 => closing low_unsigned v 64 (by decide), 0 ≤ v, v ≤ 18446744073709551615

end Elixir.Logex.IntegerLawsTest
