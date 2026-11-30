module

public import Forms.Model.Component
public import Forms.Model.SearchSelect
public import Forms.Model.Endpoints
public meta import Forms.Model.Derive

@[expose] public section
namespace Forms.ExampleForms
open Lean Forms.Model

structure BusinessPartnerSearch where
  documentId : Uuid
  text : String
  deriving ToJson, FromJson

/-- Web3 marks a partner as disabled without giving a reason. -/
inductive PartnerStanding where
  | active
  | blocked
  deriving DecidableEq, Repr, ToJson, FromJson

endpoints BusinessPartnerEndpoint where
  | search : BusinessPartnerSearch → LookupResults Uuid PartnerStanding
      at "/api/business-partners/search"

structure BusinessPartner where
  documentId : Option Uuid
  partner : Option (Reference Uuid)
  deriving FormModel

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
            | some documentId => Api.source BusinessPartnerEndpoint.search { documentId, text }
            | none => .pure .empty }
        (.const BusinessPartner.availability)]

def BusinessPartner.initial : BusinessPartner.Raw := { documentId := none, partner := none }

end Forms.ExampleForms
