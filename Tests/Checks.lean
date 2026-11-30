module

public import Forms.ExampleForms.Shipping
public import Forms.ExampleForms.Selections
public import Forms.ExampleForms.Expenses
public import Forms.Runtime.ModelForm
public import Tests.FreshId
public meta import Forms.Model.Select.Theorems

public section
namespace Tests.Checks
open Lean Forms.Model Forms.Runtime Forms.ExampleForms

private def check (message : String) (ok : Bool) : IO Unit := do
  unless ok do throw (IO.userError s!"FAIL {message}")
  IO.println s!"PASS {message}"

private def sendsSubmit
  {Γ : Context}
  {α β : Type}
  {form : Component Γ α β}
  (state : ModelForm.State form)
  : Bool :=
  (ModelForm.submit state).outbox.contains .submit

private def parcel : Shipping.Parcel.Raw := { grams := 40000, speed := .express }

private def hidden : Component [] Shipping.Parcel.Raw :=
  .visibleWhen (.const false) Shipping.form

private def direct : Component [] Shipping.Parcel.Raw :=
  .sequence Shipping.form
    (.button "Set express" (.write path[Shipping.Parcel.Field.speed] (.const .express)))

private def rowForm : Component [] ExpenseReport.Raw :=
  .void <| .list path[ExpenseReport.Field.expenses] "Expenses" (.numbered "Expense") "Add" Expense.initial <|
    .sequence
      (.visibleWhen (.const false) <|
        .checkAt path[Expense.Field.amount]
          { inputs := inputs[path[Expense.Field.amount]]
            run := fun amount => if amount > 100 then ["Row amount exceeds 100."] else [] })
      (.field path[Expense.Field.amount] "Amount" .natural)

private def issuesForm : Component [] Shipping.Parcel.Raw (List Issue) :=
  .sequence Shipping.form .issues

inductive Payload where
  | held (amount : Nat)
  deriving FormModel

private def payloadAvailability : Payload.Raw → OptionAvailability
  | .held value => if value.amount > 0 then .enabled else .disabled "Enter a positive amount."

private def payloadForm : Component [] Payload.Raw :=
  .enumWithAvailability .self "Payload" [⟨.held { amount := 0 }, "Held"⟩] (.const payloadAvailability)

def run : IO Unit := do
  let validPayload := ModelForm.openState (model := Payload) payloadForm (.held { amount := 1 }) Env.nil supply
  let invalidPayload := ModelForm.openState (model := Payload) payloadForm (.held { amount := 0 }) Env.nil supply
  check "OptionChecksUseHeldPayloadRatherThanInitialPayload"
    (sendsSubmit validPayload && validPayload.evaluation.checks.isEmpty &&
      !sendsSubmit invalidPayload && invalidPayload.evaluation.checks.map (·.message) ==
        ["Enter a positive amount."])
  let hiddenState := ModelForm.openState (model := Shipping.Parcel) hidden parcel Env.nil supply
  check "HiddenUnavailableValueBlocksSubmit"
    (!sendsSubmit hiddenState && hiddenState.evaluation.view.controls.isEmpty &&
      hiddenState.evaluation.checks.map (·.message) == ["Express takes parcels up to 30 kg."])
  let submitted := ModelForm.submit hiddenState
  check "HiddenCheckAppearsInSubmitSummary"
    (submitted.ui.status == "Express takes parcels up to 30 kg." &&
      submitted.outbox.isEmpty)
  let visible := ModelForm.openState (model := Shipping.Parcel) Shipping.form parcel Env.nil supply
  check "OptionCheckTargetsField"
    (visible.evaluation.checks.map (·.locations) == [[[.field "speed"]]])
  check "OptionCheckFocusesField"
    ((ModelForm.submit visible).outbox == [.focus (.select [.field "speed"])])
  let readOnly := Component.readOnlyWhen (.const true) Shipping.form
  let readOnlyState := ModelForm.openState (model := Shipping.Parcel) readOnly parcel Env.nil supply
  check "ReadOnlyDoesNotSuppressChecks"
    (readOnlyState.evaluation.checks == visible.evaluation.checks && !sendsSubmit readOnlyState)
  let opened := ModelForm.openState (model := Shipping.Parcel) direct
    { grams := 40000, speed := .economy } Env.nil supply
  let some button := opened.evaluation.view.controls.find? (·.label == "Set express")
    | throw (IO.userError "FAIL no Set express button")
  let changed ← IO.ofExcept (ModelForm.execute (model := Shipping.Parcel) direct opened
    (.apply button.key none))
  check "ActionCanWriteUnavailableValue"
    ((changed.value.speed matches .express) && changed.ui.rejection.isNone && !sendsSubmit changed)
  let issues := ModelForm.openState (model := Shipping.Parcel) issuesForm parcel Env.nil supply
  check "IssuesIncludesContextChecks"
    (issues.evaluation.output.map (·.message) == ["Express takes parcels up to 30 kg."])
  let rowState := ModelForm.openState (model := ExpenseReport) rowForm
    ExpenseReport.initial Env.nil supply
  check "HiddenRowCheckKeepsRowLocation"
    (rowState.evaluation.checks.map (·.locations) ==
      [[[.field "expenses", .item secondId, .field "amount"]]] && !sendsSubmit rowState)
  let noPayload : Component [] (Option Nat) (Option Unit) :=
    .zoom? (.const (some (.constructor OptionConstructor.some .self)))
      (.check (.const ["Only a present payload is checked."]))
  let noValue := noPayload.evaluate none Env.nil
  let someValue := noPayload.evaluate (some 1) Env.nil
  check "MissingSumPayloadHasNoChecks"
    (noValue.checks.isEmpty && someValue.checks.length == 1)
  let allUnavailable : Component [] Preferences.Raw :=
    .visibleWhen (.const false) <|
      .enumSetWithAvailability path[Preferences.Field.channels] "Channels"
        [⟨.email, "Email"⟩, ⟨.phone, "Phone"⟩, ⟨.post, "Post"⟩]
        (.const fun
          | .email => .disabled "Email is unavailable."
          | .phone => .enabled
          | .post => .disabled "Post is unavailable.")
  let preferences : Preferences.Raw := { priority := .normal, channels := ⟨[.email, .post], by decide⟩ }
  let multi := ModelForm.openState (model := Preferences) allUnavailable preferences Env.nil supply
  check "HiddenMultiSelectReportsEveryUnavailableValue"
    (multi.evaluation.checks.map (·.message) ==
      ["Email is unavailable.", "Post is unavailable."] && !sendsSubmit multi)

end Tests.Checks
