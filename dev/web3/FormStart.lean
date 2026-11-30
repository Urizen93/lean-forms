import Forms.Runtime.Web

open Forms.ExampleForms

def main : IO Unit := do
  Forms.Runtime.Web.checkWasmFingerprint (← IO.FS.readBinFile "web/dist/wasm/forms.wasm")
  let name := "business-partner"
  let some form := registeredForms.get? name
    | throw (IO.userError s!"Unknown form: {name}")
  IO.println (Lean.toJson (form.start name formFingerprint)).compress
