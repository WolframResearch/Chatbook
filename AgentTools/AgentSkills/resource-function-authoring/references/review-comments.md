# Answering reviewer comments

How to work on a definition notebook that came back from the Wolfram Function Repository reviewers with comments: find the comments, fix the content, reply to each one, and leave the notebook ready for the user to press "Submit Update".

## The round trip

1. The user submits the notebook. Reviewers get the whole notebook, including any `AuthorComment` cells and the Submission Notes section.
2. Reviewers add `ReviewerComment` cells, usually directly after the cell they are about.
3. The notebook comes back to the user. Its toolbar shows **Submit Update** instead of "Submit to Repository", because its TaggingRules say it is under review: `"SubmissionReviewData" -> {"Review" -> True, "SubmissionID" -> "...", ...}`.
4. The author fixes the content, replies to each comment with an `AuthorComment` cell after it, and presses Submit Update. That updates the same submission.
5. This repeats until the function is published or declined. The published notebook has no comment cells, and Submission Notes are not published.

Comment cells are never part of the function: the scrape ignores cells in the styles `"Comment"`, `"AuthorComment"`, `"ReviewerComment"` and `"Excluded"`. They stay in the notebook that is submitted, so the reviewers read them.

## Recognize the comments

- `ReviewerComment` cells have a green frame and a label with the reviewer icon ("Wolfram Function Repository Reviewer"), a date and a "Reply »" button.
- `AuthorComment` cells have a blue frame and a label with the author's Wolfram ID (an email address) or "Author", a date and a "Reply »" button.
- The label is the cell's `CellFrameLabels` option. A comment's text is usually a string, sometimes `TextData` with inline code.

With the notebook tools, ReadCells shows them as cells of style `ReviewerComment` and `AuthorComment`, in their place among the cells they discuss; To list them all with their ids, use SearchNotebook with the query `.+`, `regex: true` and the styles `ReviewerComment, AuthorComment`.

## The steps

1. **Read every comment** and the cells around it. A comment followed by an `AuthorComment` reply was answered in an earlier round; it needs a new answer only if a newer reviewer comment follows that reply.
2. **Plan a change for each comment** and show the plan to the user. Ask before acting on judgment calls: renaming the function, removing a feature, changing behavior users rely on, or disagreeing with the reviewer. A reply can also explain why something stays as it is.
3. **Make the changes inside the template sections**, with the notebook tools (the checkboxes with the evaluator: SKILL.md, "The checkbox cells"). New content outside the template sections gives the `OrphanedCells` error and is not used. After changing the definition, evaluate the affected examples and tests again.
4. **Reply to each comment** ([below](#write-a-reply)). Keep replies short and specific: what changed and where, or why nothing changed. For example: "Renamed the option to \"MaxItems\" and documented it in Details & Options."
5. **Summarize the round in Submission Notes** if there were several changes, so reviewers can see what changed at a glance.
6. **Check and test.** Ask the user to accept your notebook-tool edits, run the checker, make a private test deployment and clean it up (`references/check-and-deploy.md`).
7. **Hand over.** Save the notebook. Ask the user to read your replies, which are posted under their name, and then to press **Submit Update** on the toolbar themselves.

Never submit for the user: don't call ``DefinitionNotebookClient`SubmitRepositoryUpdate``, ``DefinitionNotebookClient`SubmitRepository`` or `ResourceSubmit`, and don't press "Submit Update" or "Submit to Repository". Submitting sends the notebook to the reviewers in the user's name, so it is the user's decision.

---

## Write a reply

A reply is an `AuthorComment` cell with a label, like the one that the toolbar's "Insert comment for reviewer" and "Reply »" make: the label shows the user's Wolfram ID (or "Author" when they are not signed in), the current time and a "Reply »" button. Put the reply directly after the comment it answers. If the comment already has replies, put it after the last one. Write it in the user's voice ("I added ...", "Renamed ..."), as it will be read as the user's.

**With the notebook tools,** write the reply with WriteCells, with the label in the `options` attribute exactly as here. `c3` stands for the id of the comment or of its last reply:

```
<cell style='AuthorComment' after='c3' CellTags='AuthorComment, CommentCell' options='CellFrameLabels -> {{None, Cell[BoxData[TemplateBox[{StyleBox[ToString[Replace[$WolframID, Except[_String] -> "Author"], InputForm], ShowStringCharacters -> False, StripOnInput -> False], AbsoluteTime[TimeZone -> 0]}, "CommentCellLabelTemplate"]], Background -> None]}, {None, None}}'>Added an example of symbolic input under Scope.</cell>
```

- The code in `options` is evaluated in the user's session when the cell is written, which fills in the ID and the time. Don't fill them in yourself. Without the label, reviewers could not see who replied or when.
- Several replies can go in one call, each with its own `after` and `options`.
- The user sees each reply as a change to accept, like your other edits.
- If you have no evaluator tool, WriteCells refuses the label. Give the user the text of each reply, and ask them to press "Reply »" on the comment and put it in.

**In a `Notebook` expression** (`references/evaluator-only.md`), make the same cell and insert it after the comment's position:

```wl
authorComment[text_String] := Cell[text, "AuthorComment",
  CellFrameLabels -> {{None, Cell[BoxData[TemplateBox[{
        StyleBox[ToString[Replace[$WolframID, Except[_String] -> "Author"], InputForm],
          ShowStringCharacters -> False, StripOnInput -> False],
        AbsoluteTime[TimeZone -> 0]}, "CommentCellLabelTemplate"]], Background -> None]}, {None, None}},
  CellTags -> {"AuthorComment", "CommentCell"}];

pos = Position[nb, Cell[_, "ReviewerComment", ___]];
nb = Insert[nb, authorComment["Added an example of symbolic input under Scope."], MapAt[# + 1 &, pos[[1]], -1]];
```

`pos[[1]]` is the first reviewer comment; insert later replies first, or recompute `pos` after each insert, so that the positions stay right. Then `Export[file, addCellIDs[nb], "NB"]` as usual.

---

## Keep these intact

- **The notebook's TaggingRules, all of them.** `"SubmissionReviewData"` holds the submission ID: without it Submit Update fails with "No submission ID found in notebook", and without `"Review" -> True` the toolbar shows "Submit to Repository" instead of Submit Update. It can hold other entries too; keep them as they are. The notebook tools don't touch TaggingRules. In the kernel, change cells only and keep the notebook's options (`references/evaluator-only.md`). To confirm the notebook is still a review notebook:

  ```wl
  CurrentValue[nbo, {TaggingRules, "SubmissionReviewData"}]
  ```

  In a returned notebook this includes `"Review" -> True` and a `"SubmissionID"`. `Inherited` means the notebook has no review data: it is not the returned notebook, or the data was lost.

- **The notebook itself.** Edit the returned notebook. Don't rebuild it with `GenerateDefinitionNotebook`, copy its content into a new template, or replace its `StyleDefinitions`: the new notebook would not carry the review data.
- **The existing comments.** Don't edit, move or delete any `ReviewerComment` or earlier `AuthorComment` cell, including the user's own earlier replies. They are the record of the review that the reviewers follow. If an earlier reply is wrong or out of date, add a new reply that says so.
- **The Title.** The submission is for that name.

The user can also reply by hand: the "Reply »" button on a comment's label inserts an empty reply right after it.
