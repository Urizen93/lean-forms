module

public import Forms.ExampleForms.Registry
public import Tests.FreshId
public import Tests.Fetch
public import Tests.Combobox
public meta import Forms.Model.Lookup.Theorems

public section
namespace Tests.LookupCandidates
open Lean Forms.Model Forms.Runtime Forms.ExampleForms

private def check (message : String) (ok : Bool) : IO Unit := do
  unless ok do throw (IO.userError s!"FAIL {message}")
  IO.println s!"PASS {message}"

private def control
  {α β : Type}
  (form : Component [] α β)
  (state : ModelForm.State form)
  (label : String)
  : IO Display.Control := do
  let some control := (ModelForm.snapshot form state).controls.find? (·.label == label)
    | throw (IO.userError s!"FAIL no control {label}")
  return control

private abbrev State := ModelForm.State BusinessPartners.form

private def execute
  (state : State)
  (event : ModelForm.Event BusinessPartnerSelection.Raw)
  : IO State :=
  IO.ofExcept
    (ModelForm.execute (model := BusinessPartnerSelection) BusinessPartners.form state event)

private def snapshot (state : State) := ModelForm.snapshot BusinessPartners.form state

private def partner (state : State) : IO Combobox.Found :=
  Combobox.find (snapshot state).view "Business partner"

private def reference (id : String) : Reference String := { id, displayText := "" }

private def choose (state : State) (id : String) : IO State := do
  execute state
    (.apply (← partner state).choice.key (some (.text (Combobox.wire (reference id)))))

private def type (state : State) (text : String) : IO State := do
  execute state (.apply (← partner state).search.key (some (.text text)))

private def settle (state : State) : IO State :=
  state.outbox.foldlM (init := state) fun state effect => match effect with
    | .fetch fetch =>
      execute state
        (.loaded fetch ((BusinessPartners.serve fetch.request).elim (.error "Not found.") .ok))
    | .submit
    | .call _
    | .focus _ => pure state

structure Restricted where
  partner : Option (Reference String)
  locked : Bool
  deriving FormModel

private def restrictedForm : Component [] Restricted.Raw :=
  .group "Restricted" [
    .field path[Restricted.Field.locked] "Locked" .checkbox,
    .lookup path[Restricted.Field.partner] "Business partner"
      (.const (Api.source BusinessPartnersEndpoint.search))
      (.const (Api.source BusinessPartnersEndpoint.resolve))
      { inputs := inputs[path[Restricted.Field.locked]]
        run := fun locked candidate =>
          if locked then .disabled "Selection is locked."
          else BusinessPartners.availability candidate }]

private def submitBlocked (state : State) : Bool :=
  !(ModelForm.submit { state with outbox := [] }).outbox.contains .submit

private def resolve
  (state : State)
  (id : String)
  (response : Except String (Option (LookupCandidate String BusinessPartnerData)))
  : IO State := do
  let request := Api.request BusinessPartnersEndpoint.resolve id
  let response := response.map toJson
  execute state (.loaded (← pendingFetch state request) response)

private def selected (id : String) : IO State := do
  let value : BusinessPartnerSelection.Raw :=
    { partner := some { id, displayText := "Saved partner" } }
  let definition := FormDefinition.ofModel BusinessPartnerSelection BusinessPartners.form value
  let (opened, _) ← IO.ofExcept (definition.openState (toJson value) supply)
  return opened

private def checkSelection : IO Unit := do
  let blocked ← selected "alpine"
  check "HeldLookupWaitsForResolution" (submitBlocked blocked &&
    blocked.evaluation.checks.map (·.message) == ["Checking the selected value…"])
  let failed ← resolve blocked "alpine" (.error "Network unavailable.")
  check "FailedLookupResolutionBlocksSubmit" (submitBlocked failed &&
    failed.evaluation.checks.map (·.message) ==
      ["Could not check the selected value: Network unavailable."])
  let missing ← resolve blocked "alpine" (.ok none)
  check "MissingLookupResolutionBlocksSubmit" (submitBlocked missing &&
    missing.evaluation.checks.map (·.message) == ["The selected value is no longer available."])
  let active := BusinessPartners.candidates.find? (·.reference.id == "barcelona")
  let mismatched ← resolve blocked "alpine" (.ok active)
  check "MismatchedLookupResolutionBlocksSubmit" (submitBlocked mismatched &&
    mismatched.evaluation.checks.map (·.message) == ["The selected value could not be resolved."])
  let candidate := BusinessPartners.candidates.find? (·.reference.id == "alpine")
  let resolved ← resolve blocked "alpine" (.ok candidate)
  let narrowed ← settle (← type resolved "nothing matches this")
  check "HeldLookupAvailabilityIndependentOfSearch" (submitBlocked narrowed &&
    narrowed.evaluation.checks.map (·.message) == ["Account is blocked."])
  let initial ← selected "barcelona"
  let resolved ← resolve initial "barcelona" (.ok active)
  let narrowed ← settle (← type resolved "nothing matches this")
  check "AvailableHeldLookupSurvivesSearchChange" (!submitBlocked narrowed &&
    narrowed.evaluation.checks.isEmpty)
  let cleared ← execute failed (.apply
    (← control BusinessPartners.form failed "Clear").key none)
  check "ClearingLookupRemovesResolutionError" (cleared.value.partner.isNone &&
    cleared.evaluation.checks.isEmpty && !submitBlocked cleared)
  let hidden := Component.visibleWhen (.const false) BusinessPartners.form
  let initial : BusinessPartnerSelection.Raw :=
    { partner := some { id := "alpine", displayText := "Saved partner" } }
  let opened := ModelForm.load hidden <|
    ModelForm.openState (model := BusinessPartnerSelection) hidden initial Env.nil supply
  let request := Api.request BusinessPartnersEndpoint.resolve "alpine"
  let loaded ← IO.ofExcept (ModelForm.execute (model := BusinessPartnerSelection) hidden opened
    (.loaded (← pendingFetch opened request) (.ok (toJson candidate))))
  check "HiddenLookupResolvesAndBlocksSubmit" (loaded.evaluation.view.controls.isEmpty &&
    loaded.evaluation.checks.map (·.message) == ["Account is blocked."] &&
    !(ModelForm.submit loaded).outbox.contains .submit)

def run : IO Unit := do
  checkSelection
  let results ← IO.ofExcept
    ((LookupResults.select BusinessPartners.candidates (fun _ => True) 5).mapError toString)
  let decoded ← IO.ofExcept
    (fromJson? (α := LookupResults String BusinessPartnerData) (toJson results))
  check "CandidatePayloadRoundtrip" (decoded.found == results.found)
  let some candidate := results.found.head? | throw (IO.userError "FAIL missing candidate")
  let duplicate := { candidate with details := { candidate.details with status := .active } }
  check "CandidateDuplicateIdsIgnorePayload"
    ((LookupResults.select [candidate, duplicate] (fun _ => True) 0).isOk |> not)
  check "CandidateDuplicateJsonRejected"
    ((fromJson? (α := LookupResults String BusinessPartnerData) (Json.mkObj [
      ("found", toJson [candidate, duplicate]), ("more", toJson false)])).isOk |> not)
  let definition :=
    FormDefinition.ofModel BusinessPartnerSelection BusinessPartners.form BusinessPartners.initial
  let (opened, _) ← IO.ofExcept (definition.openState (toJson BusinessPartners.initial) supply)
  let early ← choose opened "barcelona"
  check "CandidateChooseBeforeLoadingRejected" ((snapshot early).ui.rejection.isSome)
  let found ← settle opened
  check "CandidateDisabledReasonProjected"
    ((← partner found).choice.input.options.map (·.disabledReason) ==
      [some "Account is blocked.", none, some "Account is closed.", none,
        some "Account is blocked."])
  let wire := (snapshot found).toWire "business-partners" "test" "/api/submit"
  check "CandidatePayloadNotSentToReact" (!(toJson wire.view).compress.contains "VAT-200")
  let rejected ← choose found "alpine"
  check "CandidateForgedDisabledChoiceRejected"
    ((snapshot rejected).ui.rejection ==
      some (toString (InvocationError.disabledBranch (Combobox.wire (reference "alpine"))
        "Account is blocked.")) &&
      rejected.value.partner.isNone)
  let chosen ← choose found "barcelona"
  check "CandidateChooseStoresOnlyReference"
    (chosen.value.partner == some { id := "barcelona", displayText := "Barcelona Office" } &&
      toJson chosen.value == Json.mkObj [
        ("partner", Json.mkObj [("id", "barcelona"), ("displayText", "Barcelona Office")])])
  let rejected ← choose chosen "girona"
  check "CandidateDisabledChoicePreservesSelection"
    (rejected.value.partner == chosen.value.partner && (snapshot rejected).ui.rejection.isSome)
  let byVat ← settle (← type chosen "VAT-400")
  let byVat ← choose byVat "vic"
  check "CandidateSearchUsesTypedPayload" (byVat.value.partner.map (·.id) == some "vic")
  let unmatched ← settle (← type found "nothing matches this")
  let stale ← choose unmatched "barcelona"
  check "CandidateUnlistedChoiceRejected" ((snapshot stale).ui.rejection.isSome)

  let initial : Restricted.Raw := { partner := none, locked := false }
  let definition := FormDefinition.ofModel Restricted restrictedForm initial
  let (opened, _) ← IO.ofExcept (definition.openState (toJson initial) supply)
  let execute state event :=
    IO.ofExcept (ModelForm.execute (model := Restricted) restrictedForm state event)
  let request := Api.request BusinessPartnersEndpoint.search ""
  let found ← execute opened (.loaded (← pendingFetch opened request) (.ok (toJson results)))
  let choice := (← Combobox.find (ModelForm.snapshot restrictedForm found).view
    "Business partner").choice
  let locked ← execute found
    (.apply (← control restrictedForm found "Locked").key (some (.boolean true)))
  let barcelona := Combobox.wire (reference "barcelona")
  let rejected ← execute locked (.apply choice.key (some (.text barcelona)))
  check "CandidateAvailabilityReevaluated"
    ((ModelForm.snapshot restrictedForm rejected).ui.rejection ==
      some (toString (InvocationError.disabledBranch barcelona "Selection is locked.")) &&
      rejected.value.partner.isNone)

end Tests.LookupCandidates
