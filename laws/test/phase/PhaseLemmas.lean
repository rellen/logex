module

public import Lynx
public import Elixir.Logex.PhaseLawsTest

@[expose] public section
open Lynx
namespace Elixir.Logex.PhaseLawsTest
theorem T (next interval now : Term) (requires : «next_due:requires/3» next interval now = .ok Term.true) :
    «next_due:ensures/3» next interval now = .ok Term.true := by
  cases next <;> simp [«next_due:requires/3»] at requires
  cases interval <;> simp at requires
  cases now <;> simp at requires
  rename_i next interval now
  by_cases come : next ≤ now
  · have q := Int.emod_add_mul_ediv (now - next) interval
    have low := Int.emod_nonneg (now - next) (show interval ≠ 0 by omega)
    have high := Int.emod_lt_of_pos (now - next) requires
    have pos := Int.ediv_nonneg (show 0 ≤ now - next by omega) (show 0 ≤ interval by omega)
    have quotient := Erlang.erlang.«div/2_nonneg» (now - next) interval (by omega) (by omega)
    have late : ¬now < next := by omega
    generalize (now - next) % interval = r at q low high
    generalize (now - next) / interval = missed at q pos quotient
    have moved : (missed + 1) * interval = interval * missed + interval := by
      rw [Int.add_mul, Int.mul_comm]; omega
    have whole : (interval * missed + interval).tmod interval = 0 :=
      Int.tmod_eq_zero_of_dvd ⟨missed + 1, by rw [Int.mul_add, Int.mul_one]⟩
    have phase := Erlang.erlang.«rem/2_integers» (interval * missed + interval) interval (by omega)
    rw [whole] at phase
    have after : now < next + (interval * missed + interval) := by omega
    have close : next + (interval * missed + interval) - interval ≤ now := by omega
    have moves : next + (interval * missed + interval) - next = interval * missed + interval := by omega
    simp [«next_due:ensures/3», «in_phase?/4», Elixir.Logex.Phase.«past/3», come, late, quotient,
      moved, moves, after, close, phase]
  · simp [«next_due:ensures/3», «in_phase?/4», Elixir.Logex.Phase.«past/3», come,
      show now < next by omega, Erlang.erlang.«=:=/2»]

end Elixir.Logex.PhaseLawsTest
