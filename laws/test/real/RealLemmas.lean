module

public import Lynx
public import Elixir.Logex.RealLawsTest

@[expose] public section
open Lynx
namespace Elixir.Logex.RealLawsTest
-- an integer's count of bits, and the step of the last one kept
theorem bits_at (s : Nat) : ∀ m n : Nat, 2 ^ s ≤ m → m < 2 ^ (s + 1) →
    Elixir.Logex.Real.«bits/2» (.integer m) (.integer n) = .ok (.integer (n + s + 1 : Nat)) := by
  induction s with
  | zero =>
    intro m n low high
    obtain rfl : m = 1 := by omega
    rw [Elixir.Logex.Real.«bits/2».eq_def]
    simp [Erlang.erlang.«bsr/2»]
    rw [show (1 : Int) >>> 1 = 0 from rfl, Elixir.Logex.Real.«bits/2».eq_def]
    simp
  | succ s ih =>
    intro m n low high
    have half := ih (m / 2) (n + 1) (by omega) (by omega)
    rw [Elixir.Logex.Real.«bits/2».eq_def]
    have pos := Nat.pow_pos (n := s) (show 0 < 2 by decide)
    have nonzero : m ≠ 0 := by omega
    simp [nonzero, Erlang.erlang.«bsr/2», Int.shiftRight_eq_div_pow]
    simp at half
    rw [half]
    simp; omega
theorem step_small (m k : Nat) (small : m < 2 ^ k) :
    «step/2» (.integer m) (.integer (2 ^ k : Nat)) = .ok (.integer 1) := by
  rw [«step/2».eq_def]
  simp only [Erlang.erlang.«</2_integers», Int.ofNat_lt, small]
  simp
theorem step_at (k s : Nat) : ∀ m : Nat, 2 ^ (k + s) ≤ m → m < 2 ^ (k + s + 1) →
    «step/2» (.integer m) (.integer (2 ^ k : Nat)) = .ok (.integer (2 ^ (s + 1) : Nat)) := by
  induction s with
  | zero =>
    intro m low high
    rw [Nat.add_zero] at low high
    have half := step_small (m / 2) k (by omega)
    have large : ¬m < 2 ^ k := by simpa using low
    rw [«step/2».eq_def]
    simp only [Erlang.erlang.«</2_integers», Int.ofNat_lt, large]
    simp at half
    simp [half]
  | succ s ih =>
    intro m low high
    have twice : 2 ^ (k + (s + 1)) = 2 ^ (k + s) * 2 := Nat.pow_succ (n := 2) (m := k + s)
    have half := ih (m / 2) (by omega) (by omega)
    have large : ¬m < 2 ^ k := by
      have := Nat.pow_le_pow_right (show 0 < 2 by decide) (show k ≤ k + (s + 1) by omega)
      omega
    rw [«step/2».eq_def]
    simp only [Erlang.erlang.«</2_integers», Int.ofNat_lt, large]
    simp at half
    simp [half]
    omega
theorem left (x : Int) (n : Nat) :
    Erlang.erlang.«bsl/2» (.integer x) (.integer n) = .ok (.integer (x * 2 ^ n)) := by
  simp [Erlang.erlang.«bsl/2», Int.shiftLeft_eq]
theorem right (x : Int) (n : Nat) :
    Erlang.erlang.«bsr/2» (.integer x) (.integer n) = .ok (.integer (x / 2 ^ n)) := by
  simp [Erlang.erlang.«bsr/2», Int.shiftRight_eq_div_pow]
theorem rounded_of (q : Nat) (rest half : Int) :
    Elixir.Logex.Real.«rounded/3» (.integer q) (.integer rest) (.integer half) =
      .ok (.integer (if half < rest then q + 1 else if rest = half then q + q % 2 else q)) := by
  have odd := Erlang.erlang.«band/2_mask» q 1 (by omega)
  simp at odd
  by_cases up : half < rest <;> by_cases tie : rest = half <;>
    simp [Elixir.Logex.Real.«rounded/3», up, tie, odd]
-- a natural number of more than `k` bits, as the code rounds it
theorem rounded_at (k s m : Nat) (low : 2 ^ (k + s) ≤ m) (high : m < 2 ^ (k + s + 1)) :
    ∃ r : Int, Elixir.Logex.Real.«rounded_to/2» (.integer k) (.integer m) = .ok (.integer r) ∧
      (2 ^ (s + 1) : Int) ∣ r ∧ 2 * ((r - m).natAbs : Int) ≤ 2 ^ (s + 1) ∧
      (2 * ((r - m).natAbs : Int) < 2 ^ (s + 1) ∨ (2 * 2 ^ (s + 1) : Int) ∣ r) := by
  have large : ¬m < 2 ^ k := by
    have := Nat.pow_le_pow_right (show 0 < 2 by decide) (show k ≤ k + s by omega)
    omega
  have large : ¬(m : Int) < 2 ^ k := by exact_mod_cast large
  have bits := bits_at (k + s) m 0 low high
  have shift : (k + s + 1 : Int) - k = s + 1 := by omega
  have l := fun x => left x (s + 1)
  have r := right m (s + 1)
  have h := left 1 s
  have one := left 1 k
  simp at bits l r h one
  rw [Elixir.Logex.Real.«rounded_to/2».eq_def]
  have order : ¬(m : Int) < 0 := by omega
  simp [Erlang.erlang.«abs/1», bits, large, one, order, shift, l, r, h]
  have whole : (m / 2 ^ (s + 1) : Int) = (m / 2 ^ (s + 1) : Nat) := by simp
  rw [whole, rounded_of]
  simp [l]
  have split := Int.emod_add_mul_ediv (m : Int) (2 ^ (s + 1))
  have pos : (0 : Int) < 2 ^ s := Int.pow_pos (by decide)
  have unit : (2 ^ (s + 1) : Int) = 2 * 2 ^ s := by rw [Int.pow_succ]; omega
  have least := Int.emod_nonneg (m : Int) (show (2 ^ (s + 1) : Int) ≠ 0 by omega)
  have most := Int.emod_lt_of_pos (m : Int) (show (0 : Int) < 2 ^ (s + 1) by omega)
  generalize (m : Int) % 2 ^ (s + 1) = rest at *
  generalize (m : Int) / 2 ^ (s + 1) = q at *
  rw [Int.mul_comm] at split
  generalize (2 ^ (s + 1) : Int) = u at *
  split
  · rw [Int.add_mul, Int.one_mul]; omega
  · split
    · obtain ⟨t, even⟩ : ∃ t, q + q % 2 = 2 * t := ⟨(q + q % 2) / 2, by omega⟩
      refine ⟨?_, .inr ⟨t, by rw [even]; ac_rfl⟩⟩
      rw [Int.add_mul]
      rcases Int.emod_two_eq q with e | e <;> simp [e] <;> omega
    · omega
theorem near (r v u : Int) (pos : 0 < u) (whole : u ∣ r) (close : 2 * ((r - v).natAbs : Int) ≤ u)
    (tie : 2 * ((r - v).natAbs : Int) < u ∨ 2 * u ∣ r) :
    «nearest?/3» (.integer r) (.integer v) (.integer u) = .ok Term.true := by
  have a := Int.tmod_eq_zero_of_dvd whole
  have nonzero : u ≠ 0 := by omega
  have b := Erlang.erlang.«rem/2_integers» r u nonzero
  have c := Erlang.erlang.«rem/2_integers» r (2 * u) (by omega)
  rcases tie with tie | tie
  · simp [«nearest?/3», b, a, close, tie, Erlang.erlang.«abs/1»]
  · rw [Int.tmod_eq_zero_of_dvd tie] at c
    by_cases strict : 2 * ((r - v).natAbs : Int) < u <;>
      simp [«nearest?/3», b, a, close, c, strict, Erlang.erlang.«abs/1»]
theorem T (kept value : Term) (requires : «nearest:requires/2» kept value = .ok Term.true) :
    «nearest:ensures/2» kept value = .ok Term.true := by
  cases kept <;> simp [«nearest:requires/2»] at requires
  cases value <;> simp at requires
  rename_i k v
  obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le (show 0 ≤ k by omega)
  have one := left 1 k
  simp at one
  by_cases small : v.natAbs < 2 ^ k
  · have step := step_small v.natAbs k small
    have small : (v.natAbs : Int) < 2 ^ k := by exact_mod_cast small
    have last := near v v 1 (by decide) (Int.one_dvd v) (by simp) (.inl (by simp))
    rw [«nearest:ensures/2», Elixir.Logex.Real.«rounded_to/2».eq_def]
    simp at step
    simp [Erlang.erlang.«abs/1», one, small, step, last]
  · obtain ⟨s, low, high⟩ : ∃ s, 2 ^ (k + s) ≤ v.natAbs ∧ v.natAbs < 2 ^ (k + s + 1) := by
      have pos := Nat.pow_pos (n := k) (show 0 < 2 by decide)
      have least := Nat.log2_self_le (show v.natAbs ≠ 0 by omega)
      have most := Nat.lt_log2_self (n := v.natAbs)
      have large : k ≤ v.natAbs.log2 := by
        rcases Nat.lt_or_ge v.natAbs.log2 k with less | le
        · have := Nat.pow_le_pow_right (show 0 < 2 by decide) (show v.natAbs.log2 + 1 ≤ k from less)
          omega
        · exact le
      refine ⟨v.natAbs.log2 - k, ?_⟩
      rw [show k + (v.natAbs.log2 - k) = v.natAbs.log2 by omega]
      exact ⟨least, most⟩
    obtain ⟨r, rounded, whole, close, tie⟩ := rounded_at k s _ low high
    have step := step_at k s _ low high
    have small : ¬(v.natAbs : Int) < 2 ^ k := by exact_mod_cast small
    have pos : (0 : Int) < 2 ^ (s + 1) := Int.pow_pos (by decide)
    simp at step
    rcases Int.natAbs_eq v with up | down
    · rw [← up] at rounded close tie
      have last := near r v _ pos whole close tie
      simp [«nearest:ensures/2», rounded, Erlang.erlang.«abs/1», one, step, last]
    · have negative : v < 0 := by omega
      have same : (-r - v).natAbs = (r - (v.natAbs : Int)).natAbs := by omega
      have last := near (-r) v _ pos (Int.dvd_neg.mpr whole) (by rw [same]; exact close)
        (tie.imp (fun h => by rw [same]; exact h) Int.dvd_neg.mpr)
      have other : -v = v.natAbs := by omega
      have minus : Elixir.Logex.Real.«rounded_to/2» (.integer k) (.integer v) = .ok (.integer (-r)) := by
        rw [Elixir.Logex.Real.«rounded_to/2».eq_def]
        simp [Erlang.erlang.«abs/1», one, small, negative, other, rounded]
      simp [«nearest:ensures/2», minus, Erlang.erlang.«abs/1», one, step, last]

end Elixir.Logex.RealLawsTest
