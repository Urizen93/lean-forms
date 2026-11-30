module

public import Forms.Model.Select

public section
namespace Forms.Model

theorem SelectOptions.heldAvailability_withAvailability
  {Key α : Type}
  [DecidableEq Key]
  (options : SelectOptions Key α)
  (availability : α → OptionAvailability)
  (value : α)
  : (options.withAvailability availability).heldAvailability value = availability value := by
  rfl

theorem SelectOptions.choose_spec
  {Key α : Type}
  [DecidableEq Key]
  {options : SelectOptions Key α}
  {key : Key}
  {option : SelectOption α}
  (chosen : options.choose key = .ok option)
  : option ∈ options.options ∧ options.key option = key ∧ option.available = .enabled := by
  cases found : options.find? key with
  | none => simp [choose, found] at chosen
  | some listed =>
    cases available : listed.available with
    | disabled reason => simp [choose, found, available] at chosen
    | enabled =>
      have listed_eq : listed = option := by
        simpa [choose, found, available] using chosen
      subst listed_eq
      exact ⟨List.mem_of_find?_eq_some found,
        of_decide_eq_true (List.find?_some
          (p := fun (option : SelectOption α) => decide (options.key option = key)) found),
        available⟩

theorem SelectOptions.chooseKeeping_spec
  {Key α : Type}
  [DecidableEq Key]
  {options : SelectOptions Key α}
  {kept : List Key}
  {key : Key}
  {option : SelectOption α}
  (chosen : options.chooseKeeping kept key = .ok option)
  : option ∈ options.options ∧ options.key option = key ∧
      (option.available = .enabled ∨ key ∈ kept) := by
  cases found : options.find? key with
  | none => simp [chooseKeeping, found] at chosen
  | some listed =>
    have keyed := of_decide_eq_true (List.find?_some
      (p := fun (option : SelectOption α) => decide (options.key option = key)) found)
    cases available : listed.available with
    | enabled =>
      have listed_eq : listed = option := by
        simpa [chooseKeeping, found, available] using chosen
      subst listed_eq
      exact ⟨List.mem_of_find?_eq_some found, keyed, .inl available⟩
    | disabled reason =>
      by_cases kept_key : key ∈ kept
      · have listed_eq : listed = option := by
          simpa [chooseKeeping, found, available, kept_key] using chosen
        subst listed_eq
        exact ⟨List.mem_of_find?_eq_some found, keyed, .inr kept_key⟩
      · simp [chooseKeeping, found, available, kept_key] at chosen

theorem SelectOptions.mem_starts
  {Key α : Type}
  {options : SelectOptions Key α}
  {keep : SelectOption α → Bool}
  {item : α}
  : item ∈ (options.starts keep).val ↔
      ∃ option ∈ options.options, keep option ∧ option.start = item := by
  simp [starts, and_assoc]

end Forms.Model
