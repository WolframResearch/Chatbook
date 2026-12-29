# From session code, without a notebook, and updates

A new empty notebook is `CreateNotebook["FunctionResource"]` (SKILL.md). With only an evaluator, make the notebook as in `references/evaluator-only.md`.

## A function from the user's session

1. **Read its code.** This gives the function and all that it depends on (helpers, messages, options, global variables that it reads):

   ```wl
   Language`ExtendedFullDefinition[myCube]
   ```

2. **Agree on the name.** The Definition must define the symbol of the Title, and a session name such as `myCube` is not one for the repository.
3. **Write the Definition with the new name**, one Input cell for each function: `ClearAll`, options, messages, definitions. Use the new name everywhere, also in messages (`CubeNonNegative::neg`). Fix what the repository doesn't take: options named by new symbols, helpers in a `Module`, files and packages loaded from elsewhere. Ask the user about global data that the function uses.
4. Evaluate it, compare a few results with the user's function, and write the rest.

## A quick deployment without a notebook

When the user only wants to call the function from their cloud account, without documentation:

```wl
rf = DefineResourceFunction[myCube, "CubeNonNegative"];
CloudDeploy[rf, CloudObject["DeployedResources/Function/CubeNonNegative"], Permissions -> "Private"]
ResourceRegister[rf, "Cloud", "StoreContent" -> False];   (* so that the name works in other sessions too *)
ResourceFunction["CubeNonNegative"][2]
```

- It replaces what is at that place: if `FileExistsQ` gives `True` for the cloud object, ask first.
- Deploy publicly only when the user asks for it.
- `DefineResourceFunction` alone is for the current session.
- It has no documentation, examples or tests, and is no start for a submission. Clean up as in `references/check-and-deploy.md`.

## An update of a published function

1. **Start from the published notebook**, not from an old local copy: the submission compares the versions.

   ```wl
   CopyFile[ResourceFunction["StringCounts", "DefinitionNotebookObject"], file]   (* a new .nb file that the user agrees to *)
   NotebookOpen[file]
   ```

   `URLDownload` would save a web page instead. If the toolbar offers to update the template, leave that to the user.
2. **Keep the Title.** Another name is another function.
3. **Change the definition, the documentation, the examples and the tests together**, and evaluate the examples again.
4. **Say what changed and why in Submission Notes.** Release notes for users go into Author Notes, if the user wants them.
5. **Check, test and hand over.** The checker finds problems of single cells only after an edit or a save, so a check right after opening the file misses them. The user presses "Submit to Repository", and a dialog asks for the version: Major (can break existing code), Minor (new functionality), Bugfix. Tell them which one fits.
