import Forms.ExampleForms.FormFingerprint

open Forms.ExampleForms

def main : IO Unit := do
  let name := "business-partner"
  let some form := registeredForms.get? name
    | throw (IO.userError s!"Unknown form: {name}")
  IO.println (Lean.toJson (form.start name formFingerprint)).compress
