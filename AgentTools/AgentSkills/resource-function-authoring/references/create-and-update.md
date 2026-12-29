# From existing code, updates, and functions without documentation

A new empty notebook is `CreateNotebook["FunctionResource"]` (SKILL.md). With only an evaluator, make the notebook as in `references/evaluator-only.md`.

## A function that the user already has

1. **Find its code:** the function and all that it depends on (helpers, messages, options, global variables that it reads). If the definitions are in the user's notebook, use them as they are written there. Only for what isn't in a notebook, get them from the session:

   ```wl
   Language`ExtendedFullDefinition[myCube]
   ```

2. **Agree on the name.** The Definition must define the symbol of the Title, and a session name such as `myCube` is not one for the repository.
3. **Write the Definition with the new name**: `ClearAll`, options, messages, definitions. Use the new name everywhere, also in messages (`CubeNonNegative::neg`). Helpers are ordinary global functions: creating the resource function copies all definitions into a unique context. Fix what the repository doesn't take: options named by new symbols, and files or packages that only the user has. Ask the user about global data that the function uses.
4. Evaluate it, compare a few results with the user's function, and write the rest.

## A function without documentation

This is unusual. Assume that the user wants documentation, and make a definition notebook, also for a function that only they will use. Only if they say that they don't want any:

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
   ResourceFunction["StringCounts", "DefinitionNotebook"]
   ```

   This opens a copy that is not saved yet, and returns its `NotebookObject`. If the toolbar offers to update the template, leave that to the user.
2. **Keep the Title.** Another name is another function.
3. **Change the definition, the documentation, the examples and the tests together**, and evaluate the examples again.
4. **Say what changed and why in Submission Notes.** Release notes for users go into Author Notes, if the user wants them.
5. **Check, test and hand over** (`references/check-and-deploy.md`). The submission opens a dialog that asks for the version: Major (can break existing code), Minor (new functionality), Bugfix. Tell them which one fits.
