module

public import Forms.ExampleForms.Selections
public import Forms.Runtime.ModelForm
public import Tests.FreshId

public section
namespace Tests.Choices
open Lean Forms.Model Forms.Runtime Forms.ExampleForms

private def check (message : String) (ok : Bool) : IO Unit := do
  unless ok do throw (IO.userError s!"FAIL {message}")
  IO.println s!"PASS {message}"

private abbrev form := Preferences.form

private def control (state : ModelForm.State form) (label : String) : IO Display.Control := do
  let rendered := ModelView.render form state.value state.fetchState [] state.env state.locals
  let some control := rendered.controls.find? (·.label == label)
    | throw (IO.userError s!"FAIL missing {label}")
  return control

private def options : Display.Editor → List Display.SelectableOption
  | .choice (options := options) ..
  | .choices (options := options) .. => options
  | .field ..
  | .action
  | .hostWidget .. => []

private def value (state : ModelForm.State form) (label option : String) : IO String := do
  let some found := (options (← control state label).input).find? (·.label == option)
    | throw (IO.userError s!"FAIL missing {option}")
  return found.value

private def reason (state : ModelForm.State form) (option : String) : IO (Option String) := do
  let some found := (options (← control state "Channels").input).find? (·.label == option)
    | throw (IO.userError s!"FAIL missing {option}")
  return found.disabledReason

private def execute
  (state : ModelForm.State form)
  (label : String)
  (argument : Input)
  : IO (ModelForm.State form) := do
  let key := (← control state label).key
  IO.ofExcept (ModelForm.execute (model := Preferences) form state (.apply key (some argument)))

private def prioritize
  (state : ModelForm.State form)
  (priority : String)
  : IO (ModelForm.State form) := do
  execute state "Priority" (.text (← value state "Priority" priority))

private def checkChannels
  (state : ModelForm.State form)
  (channels : List String)
  : IO (ModelForm.State form) := do
  execute state "Channels" (.texts (← channels.mapM (value state "Channels")))

private def submitted (state : ModelForm.State form) : Bool :=
  (ModelForm.execute (model := Preferences) form state .submit).toOption.any fun state =>
    state.outbox.any fun effect => effect == .submit

private def channels (state : ModelForm.State form) : List Channel.Raw :=
  state.value.channels.val

def run : IO Unit := do
  let opened := ModelForm.openState (model := Preferences) form Preferences.initial Env.nil supply
  check "ChoicesOptionEnabled" ((← reason opened "Post") == none)
  let both ← checkChannels opened ["Post", "Email"]
  check "ChoicesWriteInOptionOrder" (channels both == [.email, .post])
  let urgent ← prioritize opened "High"
  check "ChoicesOptionDisabledWithReason"
    ((← reason urgent "Post") == some "Post is too slow for high priority.")
  let refused ← checkChannels urgent ["Email", "Post"]
  check "ChoicesRefuseNewlyCheckedDisabledOption"
    (channels refused == [.email] && refused.ui.rejection == some (toString
      (InvocationError.disabledBranch (← value urgent "Channels" "Post")
        "Post is too slow for high priority.")))
  let kept ← prioritize both "High"
  check "ChoicesKeepCheckedDisabledOption"
    (channels kept == [.email, .post] &&
      (← control kept "Channels").errors == ["Post is too slow for high priority."])
  check "CheckedDisabledOptionBlocksSubmit" (!submitted kept)
  let phone ← checkChannels kept ["Email", "Phone", "Post"]
  check "ChoicesAcceptKeptDisabledOption" (channels phone == [.email, .phone, .post])
  let unchecked ← checkChannels phone ["Email", "Phone"]
  check "UncheckingDisabledOptionUnblocksSubmit"
    (channels unchecked == [.email, .phone] && submitted unchecked)

end Tests.Choices
