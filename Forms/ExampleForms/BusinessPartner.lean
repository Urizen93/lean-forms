module

public import Forms.Model.Component
public import Forms.Model.SearchSelect
public import Std.Http.Data.URI.Encoding
public meta import Forms.Model.Derive

@[expose] public section
namespace Forms.ExampleForms
open Lean Forms.Model

/-- Web3 marks a partner as disabled without giving a reason. -/
inductive PartnerStanding where
  | active
  | blocked
  deriving DecidableEq, Repr, ToJson, FromJson

structure BusinessPartner where
  documentId : Option Uuid
  partner : Option (Reference Uuid)
  deriving FormModel

structure BusinessPartner.Row where
  Id : Uuid
  DisplayValue : String
  Disabled : Bool
  deriving FromJson

def BusinessPartner.decodeResults
  (json : Json)
  : Except String (LookupResults Uuid PartnerStanding) := do
  let more ← json.getObjValAs? Bool "HasMore"
  let rows ← json.getObjValAs? (Option (List BusinessPartner.Row)) "Values"
  let candidates := (rows.getD []).map fun row =>
    { reference := { id := row.Id, displayText := row.DisplayValue }
      details := if row.Disabled then PartnerStanding.blocked else .active }
  (LookupResults.ofList candidates more).mapError toString

def BusinessPartner.request (documentId : Uuid) (text : String) : HttpRequest :=
  let entity := "BusinessPartnerWithMetadataAndDetails"
  let path := s!"/api/prediction-lookup/{documentId.value}/oneunlinked/{entity}/{entity}"
  let page := "/00000000-0000-0000-0000-000000000000?listStart=0&listCount=20"
  let encoded := Std.Http.URI.EncodedQueryString.encode text Std.Http.Internal.Char.isUnreserved
  let search := if text.isEmpty then "" else "&search=" ++ encoded.toString
  { method := .get, url := path ++ page ++ search, body := none }

def BusinessPartner.availability
  (candidate : LookupCandidate Uuid PartnerStanding)
  : OptionAvailability :=
  match candidate.details with
  | .active => .enabled
  | .blocked => .disabled "This business partner is blocked."

def BusinessPartner.form : Component [] BusinessPartner.Raw :=
  .group "Business partner lookup" [
    .onChange (fun before after =>
      if before.documentId == after.documentId then 1
      else .write path[BusinessPartner.Field.partner] (.const none)) <|
      .field path[BusinessPartner.Field.documentId] "Document ID" (.optional .uuid),
    .disabledWhen
      { inputs := inputs[path[BusinessPartner.Field.documentId]], run := Option.isNone } <|
      .lookup path[BusinessPartner.Field.partner] "Business partner"
        { inputs := inputs[path[BusinessPartner.Field.documentId]]
          run := fun documentId text => match documentId with
            | some documentId =>
              .fetch (BusinessPartner.request documentId text) BusinessPartner.decodeResults
            | none => .pure .empty }
        (.const BusinessPartner.availability)]

def BusinessPartner.initial : BusinessPartner.Raw := { documentId := none, partner := none }

end Forms.ExampleForms
