module

public import Forms.Model.Lookup
public import Std.Data.String.ToNat

@[expose] public section
namespace Forms.Model

structure SelectOption (α : Type) where
  label : String
  start : α
  available : OptionAvailability

structure SelectOptions (Key α : Type) where
  keyOf : α → Key
  options : List (SelectOption α)
  /-- When absent, the listed option determines held-value availability by key. -/
  heldAvailability? : Option (α → OptionAvailability)
  keys_nodup : options.map (keyOf ·.start) |>.Nodup := by simp <;> decide
  labels_nodup : options.map SelectOption.label |>.Nodup := by simp <;> decide

def SelectOptions.key
  {Key α : Type}
  (options : SelectOptions Key α)
  (option : SelectOption α)
  : Key :=
  options.keyOf option.start

def SelectOptions.withAvailability
  {Key α : Type}
  (options : SelectOptions Key α)
  (availability : α → OptionAvailability)
  : SelectOptions Key α where
  keyOf := options.keyOf
  heldAvailability? := some availability
  options := options.options.map fun option =>
    { option with available := availability option.start }
  keys_nodup := by simpa [Function.comp_def] using options.keys_nodup
  labels_nodup := by simpa [Function.comp_def] using options.labels_nodup

instance {n : Nat} : Key (Fin n) where
  encode index := Nat.repr index.val
  decode text :=
    text.toNat?.bind fun index => if valid : index < n then some ⟨index, valid⟩ else none
  decode_encode index := by simp [index.isLt]
  encode_ne_empty _ := Nat.repr_ne_empty

def SelectOptions.tab
  {n : Nat}
  (label : Fin n → String)
  (index : Fin n)
  : SelectOption (Fin n) :=
  { label := label index, start := index, available := .enabled }

def SelectOptions.tabsLabeled
  {n : Nat}
  (label : Fin n → String)
  (labels_nodup : ((List.finRange n).map (tab label) |>.map SelectOption.label).Nodup)
  : SelectOptions (Fin n) (Fin n) where
  keyOf := id
  heldAvailability? := none
  options := (List.finRange n).map (tab label)
  keys_nodup := by simpa [tab, Function.comp_def] using List.nodup_finRange n
  labels_nodup

/-- Suffixes each repeated label with its count so far: `a, a, b` becomes `a (1), a (2), b`. -/
def SelectOptions.countRepeats
  {n : Nat}
  (labels : Vector String n)
  (index : Fin n)
  : String :=
  let label := labels[index]
  if labels.toList.count label > 1 then
    s!"{label} ({(labels.toList.take index.val).count label + 1})"
  else
    label

/-- Counts repeated labels, or numbers the tabs when the counted labels still clash. -/
def SelectOptions.tabs
  {n : Nat}
  (labels : Vector String n)
  : SelectOptions (Fin n) (Fin n) :=
  if given : ((List.finRange n).map (tab (labels[·])) |>.map SelectOption.label).Nodup then
    tabsLabeled (labels[·]) given
  else if counted :
      ((List.finRange n).map (tab (countRepeats labels)) |>.map SelectOption.label).Nodup then
    tabsLabeled (countRepeats labels) counted
  else
    tabsLabeled (fun index => Nat.repr (index.val + 1)) (by
      simpa [tab, Function.comp_def] using
        (List.nodup_finRange n).map (f := fun index : Fin n => Nat.repr (index.val + 1))
          fun first second same => Fin.ext (by simpa using same))

theorem SelectOptions.tabs_keys
  {n : Nat}
  (labels : Vector String n)
  : (SelectOptions.tabs labels).options.map (·.start) = List.finRange n := by
  unfold SelectOptions.tabs
  split
  · simp [tabsLabeled, tab, Function.comp_def]
  · split <;> simp [tabsLabeled, tab, Function.comp_def]

inductive SelectOptionError where
  | unlisted
  | disabled (reason : String)
  deriving DecidableEq, Repr

def SelectOptions.find?
  {Key α : Type}
  [DecidableEq Key]
  (options : SelectOptions Key α)
  (key : Key)
  : Option (SelectOption α) :=
  options.options.find? fun option => decide (options.key option = key)

def SelectOptions.heldAvailability
  {Key α : Type}
  [DecidableEq Key]
  (options : SelectOptions Key α)
  (value : α)
  : OptionAvailability :=
  match options.heldAvailability? with
  | some available => available value
  | none => match options.find? (options.keyOf value) with
    | none => .enabled
    | some option => option.available

def SelectOptions.choose
  {Key α : Type}
  [DecidableEq Key]
  (options : SelectOptions Key α)
  (key : Key)
  : Except SelectOptionError (SelectOption α) :=
  match options.find? key with
  | none => .error .unlisted
  | some option => match option.available with
    | .enabled => .ok option
    | .disabled reason => .error (.disabled reason)

/-- Accepts a disabled option whose key is in `kept`. -/
def SelectOptions.chooseKeeping
  {Key α : Type}
  [DecidableEq Key]
  (options : SelectOptions Key α)
  (kept : List Key)
  (key : Key)
  : Except SelectOptionError (SelectOption α) :=
  match options.find? key with
  | none => .error .unlisted
  | some option => match option.available with
    | .enabled => .ok option
    | .disabled reason => if key ∈ kept then .ok option else .error (.disabled reason)

def SelectOptions.starts
  {Key α : Type}
  (options : SelectOptions Key α)
  (keep : SelectOption α → Bool)
  : { items : List α // items.Nodup } :=
  ⟨(options.options.filter keep).map (·.start), by
    have keyed := options.keys_nodup.sublist
      ((List.filter_sublist (p := keep)).map fun option => options.keyOf option.start)
    exact List.Nodup.of_map options.keyOf (by simpa [List.map_map, Function.comp_def] using keyed)⟩

end Forms.Model
