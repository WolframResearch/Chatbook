# Answering reviewer comments

A notebook that comes back from review has `ReviewerComment` cells, usually right after the cell that they are about, and its toolbar says "Submit Update". The author changes the content, answers each comment with an `AuthorComment` cell, and presses that button. Comments are never published.

## Steps

1. **Find the comments:** SearchNotebook with the query `.+`, `regex: true` and the styles `ReviewerComment, AuthorComment` lists them. Read the cells around them. A comment with a reply after it is answered, unless a newer reviewer comment follows.
2. **Plan a change for each one** and show the plan to the user. Ask before a judgment call: a new name, a removed feature, a change that users would notice, a disagreement with the reviewer. A reply can also say why something stays as it is.
3. **Make the changes** in the sections of the template. After a change of the definition, evaluate the examples and tests again.
4. **Reply to each comment**, right after it or after its last reply, in the user's voice: what changed and where, or why nothing did.

   ```
   <cell style='AuthorComment' after='c31'>Renamed the option to "MaxItems" and documented it in Details & Options.</cell>
   ```

   The frame, the author's name and the time are added for you.
5. **Sum up the round in Submission Notes** if there were several changes.
6. **Check and test** (`references/check-and-deploy.md`).
7. **Hand over:** ask the user to read the replies, which are posted under their name, to save, and to press **Submit Update** themselves. Never call ``DefinitionNotebookClient`SubmitRepositoryUpdate``.

## Keep intact

- **The returned notebook itself.** Its TaggingRules hold the submission's ID: without `"SubmissionReviewData"` the update can't be submitted. Don't copy the content into a new notebook, and don't change the notebook's options. The notebook tools leave them alone.
- **Every comment and earlier reply**, in its place, also the user's own. If a reply is out of date, add a new one.
- **The Title:** the submission is for that name. If a reviewer asks for another name, agree on it with the user.
