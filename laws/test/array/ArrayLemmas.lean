module

public import Lynx
public import Elixir.Logex.ArrayLawsTest

@[expose] public section
open Lynx
namespace Elixir.Logex.ArrayLawsTest
theorem element_at (es : Array Term) (n : Nat) (lt : n < es.size) :
    Erlang.erlang.«element/2» (.integer (n + 1)) (.tuple es) = .ok es[n] := by
  simp [Erlang.erlang.«element/2», show (1 : Int) ≤ n + 1 by omega, lt]
theorem set_at (es : Array Term) (n : Nat) (lt : n < es.size) (v : Term) :
    Erlang.erlang.«setelement/3» (.integer (n + 1)) (.tuple es) v = .ok (.tuple (es.set n v)) := by
  simp [Erlang.erlang.«setelement/3», show (1 : Int) ≤ n + 1 by omega,
    show (n : Int) + 1 ≤ es.size by omega]
theorem within_cons (value i index : Term) (h : «within?/2» value (.cons i index) = .ok Term.true) :
    ∃ (entries : Array Term) (n : Nat) (lt : n < entries.size), value = .tuple entries ∧ i = .integer n ∧
      (index = .nil ∨ «within?/2» entries[n] index = .ok Term.true) := by
  rw [«within?/2».eq_def] at h
  cases value <;> try (cases index <;> simp at h; done)
  rename_i entries
  cases i <;> try (cases index <;> simp at h; done)
  rename_i n
  by_cases nil : index = .nil
  · subst nil
    simp [Erlang.erlang.«tuple_size/1»] at h
    obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le h.1
    exact ⟨entries, n, by omega, rfl, rfl, .inl rfl⟩
  · simp [nil, Erlang.erlang.«tuple_size/1»] at h
    obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le h.1
    have lt : n < entries.size := by omega
    refine ⟨entries, n, lt, rfl, rfl, .inr ?_⟩
    have := h.2.2
    rw [element_at _ _ lt] at this
    simpa using this
theorem within_nil (value index : Term) (h : «within?/2» value index = .ok Term.true) :
    ∃ i rest, index = .cons i rest := by
  rw [«within?/2».eq_def] at h
  cases index <;> simp at h
  exact ⟨_, _, rfl⟩
theorem put_total (index : Term) : ∀ (value element : Term), «within?/2» value index = .ok Term.true →
    ∃ after, Elixir.Logex.Array.«put/3» value index element = .ok after ∧
      Elixir.Logex.Array.«fetch/2» after index = .ok element := by
  induction index with
  | cons i index _ ih =>
    intro value element h
    obtain ⟨es, n, lt, rfl, rfl, rest⟩ := within_cons _ _ _ h
    by_cases nil : index = .nil
    · subst nil
      refine ⟨.tuple (es.set n element), ?_, ?_⟩
      · simp [Elixir.Logex.Array.«put/3», set_at _ _ lt]
      · simp [Elixir.Logex.Array.«fetch/2», element_at _ n (show n < (es.set n element).size by simpa)]
    · have rest := rest.resolve_left nil
      obtain ⟨inner, put, fetch⟩ := ih _ element rest
      refine ⟨.tuple (es.set n inner), ?_, ?_⟩
      · rw [Elixir.Logex.Array.«put/3».eq_def]
        simp [element_at _ _ lt, put, set_at _ _ lt]
      · rw [Elixir.Logex.Array.«fetch/2».eq_def]
        simp [element_at _ n (show n < (es.set n inner).size by simpa), fetch]
  | _ => intro value element h; obtain ⟨_, _, h⟩ := within_nil _ _ h; cases h

theorem fetch_total (index : Term) : ∀ value : Term, «within?/2» value index = .ok Term.true →
    ∃ found, Elixir.Logex.Array.«fetch/2» value index = .ok found := by
  induction index with
  | cons i index _ ih =>
    intro value h
    obtain ⟨es, n, lt, rfl, rfl, rest⟩ := within_cons _ _ _ h
    by_cases nil : index = .nil
    · subst nil
      exact ⟨es[n], by simp [Elixir.Logex.Array.«fetch/2», element_at _ _ lt]⟩
    · obtain ⟨found, fetch⟩ := ih _ (rest.resolve_left nil)
      exact ⟨found, by rw [Elixir.Logex.Array.«fetch/2».eq_def]; simp [element_at _ _ lt, fetch]⟩
  | _ => intro value h; obtain ⟨_, _, h⟩ := within_nil _ _ h; cases h
-- every put writes one entry, and a fetch by another entry reads what was there
theorem put_entry (es : Array Term) (n : Nat) (lt : n < es.size) (index element : Term)
    (h : «within?/2» (.tuple es) (.cons (.integer n) index) = .ok Term.true) :
    ∃ v, Elixir.Logex.Array.«put/3» (.tuple es) (.cons (.integer n) index) element =
      .ok (.tuple (es.set n v)) ∧ (index = .nil ∨
        Elixir.Logex.Array.«put/3» es[n] index element = .ok v) := by
  by_cases nil : index = .nil
  · subst nil
    exact ⟨element, by simp [Elixir.Logex.Array.«put/3», set_at _ _ lt], .inl rfl⟩
  · obtain ⟨es', n', lt', e, e', rest⟩ := within_cons _ _ _ h
    cases e; cases e'
    obtain ⟨v, put, _⟩ := put_total _ _ element (rest.resolve_left nil)
    exact ⟨v, by rw [Elixir.Logex.Array.«put/3».eq_def]; simp [element_at _ _ lt, put, set_at _ _ lt], .inr put⟩
theorem fetch_entry (es : Array Term) (n : Nat) (lt : n < es.size) (index : Term) (nil : index ≠ .nil) :
    Elixir.Logex.Array.«fetch/2» (.tuple es) (.cons (.integer n) index) =
      Elixir.Logex.Array.«fetch/2» es[n] index := by
  rw [Elixir.Logex.Array.«fetch/2».eq_def]; simp [element_at _ _ lt]
theorem put_apart (index : Term) : ∀ (value other element : Term),
    «within?/2» value index = .ok Term.true → «within?/2» value other = .ok Term.true →
    «apart?/2» index other = .ok Term.true →
    ∃ after, Elixir.Logex.Array.«put/3» value index element = .ok after ∧
      Elixir.Logex.Array.«fetch/2» after other = Elixir.Logex.Array.«fetch/2» value other := by
  induction index with
  | cons i index _ ih =>
    intro value other element h k apart
    obtain ⟨j, others, rfl⟩ := within_nil _ _ k
    obtain ⟨es, n, lt, rfl, rfl, rest⟩ := within_cons _ _ _ h
    obtain ⟨_, m, lm, e, rfl, restm⟩ := within_cons _ _ _ k
    cases e
    obtain ⟨v, put, inner⟩ := put_entry es n lt index element h
    refine ⟨_, put, ?_⟩
    have size : m < (es.set n v).size := by simpa
    by_cases same : n = m
    · subst same
      simp [«apart?/2», Erlang.erlang.«=/=/2»] at apart
      have nil : index ≠ .nil := by rintro rfl; simp [«apart?/2»] at apart
      have nil' : others ≠ .nil := by rintro rfl; cases index <;> simp [«apart?/2»] at apart
      obtain ⟨after, put', fetch⟩ := ih _ others element (rest.resolve_left nil) (restm.resolve_left nil') apart
      rw [put'] at inner
      have := inner.resolve_left nil
      cases this
      rw [fetch_entry _ _ size _ nil', fetch_entry _ _ lt _ nil']
      simpa using fetch
    · by_cases nil' : others = .nil
      · subst nil'
        simp [Elixir.Logex.Array.«fetch/2», element_at _ _ size, element_at _ _ lm, Array.getElem_set, same]
      · rw [fetch_entry _ _ size _ nil', fetch_entry _ _ lm _ nil']
        simp [Array.getElem_set, same]
  | _ => intro value _ element h; obtain ⟨_, _, h⟩ := within_nil _ _ h; cases h
theorem T1 (value index element : Term) (requires : «fetch_after_put:requires/3» value index element = Except.ok Lynx.Term.true) :
    «fetch_after_put:ensures/3» value index element = Except.ok Lynx.Term.true := by
  obtain ⟨after, put, fetch⟩ := put_total index value element requires
  simp [«fetch_after_put:ensures/3», put, fetch, Erlang.erlang.«=:=/2»]

theorem T2 (value index other element : Term) (requires : «put_keeps_others:requires/4» value index other element = Except.ok Lynx.Term.true) :
    «put_keeps_others:ensures/4» value index other element = Except.ok Lynx.Term.true := by
  simp [«put_keeps_others:requires/4»] at requires
  obtain ⟨⟨h, k⟩, apart⟩ := requires
  obtain ⟨after, put, fetch⟩ := put_apart index value other element h k apart
  obtain ⟨found, there⟩ := fetch_total other value k
  simp [«put_keeps_others:ensures/4», put, fetch, there, Erlang.erlang.«=:=/2»]

end Elixir.Logex.ArrayLawsTest
