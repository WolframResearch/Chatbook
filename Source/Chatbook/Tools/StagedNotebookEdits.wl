(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`NotebookTools`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* The notebook tools where the front end does not make snapshots (FrontEnd`NotebookSnapshot): 15.0 and the stock 16.0.0.
   NotebookTools.wl loads this file, which shares its private context.

   * The edits of a chat's turn go to one hidden copy of the notebook (hiddenCopy). At the end of the turn the copy is
     closed, and what changed in it is kept in the kernel as a proposal (offerEdits, $pendingEdits).
   * A bar attached to the notebook offers Review, Discard and Apply. Apply is the only thing that writes to the user's
     notebook. It has to be a button in a cell that is attached to that notebook: only its writes are one correct Undo
     step. Writes of the chat's own evaluation are undone in a wrong order, or not at all (sidebar), and those of a
     button in another window too. So Apply in the review window presses the bar's button, and so does the end of the
     turn if the user lets the notebook's edits be applied without asking (autoApplyEditsQ, the bar's menu).
   * The user's version wins: whenever a proposal is used, it is compared with the notebook as it is then, and an edit of
     a cell that the user changed, moved or deleted since the copy was made is left out (editPlan).
   * The chat's next call for the notebook goes on from the proposal (replayEdits), and the model is told what the user
     did with it at its next call for the notebook ($editNotes). Other chats can't edit the notebook until the user has
     decided, nor while the chat's turn is running (requireEditable).
   * Known gaps: a proposal is gone if the user closes the notebook or quits the kernel (the bar goes too, and a click
     on a button of the review closes it). If two kernels have a turn for the same notebook at the same time, the bar
     of the one that ends last replaces the other. Regenerate of an answer before the last one adds its edits again
     (undoTurnEdits).

   docs/staged-notebook-edits.md describes it, and says what to remove with this file once every supported front end makes
   snapshots. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration and State*)

(* Whether this flow is the one in use. Delayed, since the MX is built without a front end. The tests of the flow with
   snapshots Block it as False. *)
$stagedEdits := ! TrueQ @ $CloudEvaluation && $FrontEnd =!= Null && ! (sufficientVersionQ[ 16.0 ] && snapshotPacketQ[ ]);

$editsBarTag     = "NotebookEditsBar";
$fileCopyPrefix  = "ChatbookNotebookCopy-";
$maxPendingEdits = 10; (* proposals kept at a time, and notes for the model *)

(* Not reset if this file is loaded again.
     $copiedCells    hidden copy of a notebook -> its cells when it was made, as ExpressionUUID -> cell. The content of
                     outputs is not kept: it can be large, and changes without the user.
     $pendingEdits   window of a notebook (windowID) -> its proposal: <|
                         "Chat", "Notebook", "ID", "Title"
                         "Input"      the chat input cell of its last turn
                         "Before"     the proposal as it was before that turn, or None (undoTurnEdits)
                         "Evaluator"  that of the chat, for the buttons
                         "Serial"     what the buttons name it by
                         "Start"      the cells of the notebook when the copy was made ($copiedCells)
                         "Final"      the ExpressionUUIDs of the copy's cells at the end of the turn, in order
                         "Cells"      ExpressionUUID -> cell, for the cells that calls changed or made
                         "Left"       the same for cells whose edits were left out when the turn went on from the
                                      proposal before it (replayEdits)
                         "Review"     the review window, once there is one |>
     $editNotes      { chat, window } -> what the chat's model is told at its next call for the notebook *)
If[ ! AssociationQ @ $copiedCells, $copiedCells = <| |> ];
If[ ! AssociationQ @ $pendingEdits, $pendingEdits = <| |> ];
If[ ! AssociationQ @ $editNotes, $editNotes = <| |> ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions for Functions of NotebookTools.wl*)

(* A definition with a condition comes before one with the same pattern that has none, so with $stagedEdits these come
   before those of NotebookTools.wl. Each has to have the pattern that it has there. That order does not hold for a
   function without arguments: notebookToolsSupportedQ and showToolCallEdits ask for $stagedEdits themselves. *)

notebookFrontEnd[ "Snapshot", source_ ] /; $stagedEdits := Quiet @ hiddenCopy @ source;
notebookFrontEnd[ "Close", nb_NotebookObject ] /; $stagedEdits := Quiet @ closeHiddenCopy @ nb;

(* At the end of the turn, for an open notebook (showEdits) *)
showInPlace[ record_Association ] /; $stagedEdits := offerEdits @ record;

(* Before a call reads or edits an open notebook: what the user did with the chat's last proposal for it *)
reportUserChanges[ nb_NotebookObject, _String ] /; $stagedEdits := With[ { key = { currentChat[ ], windowID @ nb } },
    addUserChangesNote @ Lookup[ $editNotes, Key @ key, "" ];
    $editNotes = KeyDrop[ $editNotes, { key } ]
];

(* The chat goes on from its edits that the user has not applied yet. Without them this is the newSnapshot of
   NotebookTools.wl. *)
newSnapshot[ source_Association ] /; $stagedEdits && AssociationQ @ chatEdits @ source :=
    replayEdits[ chatEdits @ source, Block[ { $pendingEdits = <| |> }, newSnapshot @ source ] ];

(* It also reads the notebook with them. Other notebooks are read as with snapshots. *)
withNotebook[ spec_, function_ ] /; $stagedEdits && AssociationQ @ chatEdits @ resolveNotebook[ spec, True ] :=
    withRecord[ newSnapshot @ resolveNotebook[ spec, True ], function ];

(* As with snapshots, but only an open or a new notebook can be edited, and the result says that the edits wait *)
withSnapshot[ spec_, function_ ] /; $stagedEdits := With[ { target = resolveNotebook[ spec, True ] },
    requireEditable @ target;
    If[ StringQ @ target,
        withWaitingText[ target, withRecord[ $snapshots @ target, function ] ],
        reportUserChanges[ target[ "Source" ], target[ "SourceID" ] ];
        With[ { record = newSnapshot @ target },
            WithCleanup[
                withWaitingText[ record[ "Name" ], withRecord[ record, function ] ],
                If[ $snapshots[ record[ "Name" ], "Edits" ] === None, closeSnapshot @ record[ "Name" ] ]
            ]
        ]
    ]
];

closeNotebook[ args_Association ] /; $stagedEdits && MatchQ[ $snapshots[ resolveNotebook[ args[ "notebook" ], False ], "Source" ], _NotebookObject ] :=
    toolError[ "This is an open notebook, so there is nothing to close. Your edits of it stay, as the results of your edits said." ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Hidden Copies*)

(* What stands for a front end snapshot (notebookFrontEnd "Snapshot"): a hidden notebook with the cells of the source
   under their ExpressionUUIDs. Reading the cells evaluates no more than the tools' own reads, and a file evaluates
   nothing. NotebookGet would also evaluate the options of the notebook. *)
hiddenCopy // beginDefinition;

hiddenCopy[ None ] := NotebookPut[ Notebook @ { }, Visible -> False ];

hiddenCopy[ nb_NotebookObject ] := Module[ { cells, copy },
    cells = Replace[ Cells @ nb, objects: { __ } :> NotebookRead[ objects, "IncludeUUIDs" -> True ] ];
    copy  = NotebookPut[ Notebook[ cells, Sequence @@ Options[ nb, { StyleDefinitions, Editable, Deletable } ] ], Visible -> False ];
    $copiedCells[ copy ] = Association[ cellUUID @ # -> If[ generatedCellQ @ #, Cell[ "", "Output" ], # ] & /@ cells ];
    copy
];

(* Opening the file itself would give the user's notebook if they open the file later *)
hiddenCopy[ file_String ] := With[ { copy = FileNameJoin @ { $TemporaryDirectory, $fileCopyPrefix <> CreateUUID[ ] <> ".nb" } },
    CopyFile[ file, copy ];
    NotebookOpen[ copy, Visible -> False ]
];

hiddenCopy // endDefinition;


closeHiddenCopy // beginDefinition;

closeHiddenCopy[ nb_NotebookObject ] := With[ { file = NotebookFileName @ nb },
    NotebookClose @ nb;
    KeyDropFrom[ $copiedCells, nb ];
    If[ StringQ @ file && StringStartsQ[ FileNameTake @ file, $fileCopyPrefix ], DeleteFile @ file ]
];

closeHiddenCopy // endDefinition;


(* Only a notebook that is open can show a bar, so a file is only read. An open notebook with the bar of another chat, also
   one of another kernel, is not edited before the user has decided. Nor is one that another chat has a copy of, whose
   turn is then still running: the turns of ACP windows' agents run at the same time as other chats, and newSnapshot
   would discard that copy with its edits. The argument is what resolveNotebook gives. *)
requireEditable // beginDefinition;

requireEditable[ handle_String ] := requireEditable @ $snapshots @ handle;

requireEditable[ KeyValuePattern[ "Source" -> file_String ] ] := toolError[
    "`1` is not open. In this version of Wolfram only open notebooks can be edited: ask the user to open it, then name it by its file. Nothing was written.",
    file
];

requireEditable[ target: KeyValuePattern[ "Source" -> nb_NotebookObject ] ] := Which[
    AnyTrue[ $snapshots, #[ "Chat" ] =!= currentChat[ ] && sameSourceQ[ #[ "Source" ], nb ] & ],
        toolError[
            "Another chat is editing `1`. Nothing was written. Its edits are proposed to the user when its turn ends: ask the user to apply or discard them first.",
            quoted @ inlineText @ target[ "Title" ]
        ],
    chatEdits @ nb === None && editsBars @ nb =!= { },
        toolError[
            "`1` has proposed edits of another chat that wait for the user's decision. Nothing was written. Ask the user to apply or discard them first, with the bar at the top of the notebook.",
            quoted @ inlineText @ target[ "Title" ]
        ]
];

requireEditable[ _Association ] := Null;

requireEditable // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Proposals*)

windowID // beginDefinition;
windowID[ NotebookObject[ _String, window_String, ___ ] ] := window;
windowID[ nb_NotebookObject ] := nb;
windowID // endDefinition;


cellObjects // beginDefinition;
cellObjects[ nb_NotebookObject ] := Association @ cellsByUUID @ Cells @ nb;
cellObjects // endDefinition;


(* At the end of a turn (showEdits, which then closes the copy): keeps what the turn's calls did to the hidden copy of
   an open notebook as a proposal, and shows its bar. If the notebook's edits are approved (autoApplyEditsQ), the bar's
   Apply is pressed, which runs when the turn has ended. *)
offerEdits // beginDefinition;

offerEdits[ record_Association ] := Module[ { objects, start, final, edits, plan },
    objects = cellObjects @ record[ "Notebook" ];
    start   = $copiedCells @ record[ "Notebook" ];
    final   = Keys @ objects;
    edits   = <|
        "Chat"      -> record[ "Chat" ],
        "Input"     -> $evaluationCell,
        "Before"    -> Lookup[ record, "Before", None ],
        "Evaluator" -> AbsoluteCurrentValue[ Replace[ $evaluationCell, Except[ _CellObject ] -> $FrontEnd ], Evaluator ],
        "Notebook"  -> record[ "Source" ],
        "ID"        -> record[ "SourceID" ],
        "Title"     -> record[ "Title" ],
        "Serial"    -> CreateUUID[ ],
        "Start"     -> start,
        "Final"     -> final,
        "Cells"     -> readByUUID[ objects, Union[ Intersection[ final, record[ "Edits" ] ], Complement[ final, Keys @ start ] ] ],
        "Left"      -> KeyDrop[ Lookup[ record, "Left", <| |> ], record[ "Edits" ] ]
    |>;
    plan    = editPlan @ edits;
    If[ ! emptyPlanQ @ plan,
        With[ { bar = keepEdits[ edits, plan ] },
            If[ autoApplyEditsQ @ edits[ "Notebook" ], pressButton[ edits[ "Notebook" ], bar, "NotebookEditsApply" ] ]
        ]
    ]
];

offerEdits // endDefinition;


(* Proposals for notebooks that the user closed are forgotten here. Known edge case: of more than $maxPendingEdits others,
   the oldest goes, with its bar. *)
keepEdits // beginDefinition;

keepEdits[ edits_Association, plan_Association ] := (
    $pendingEdits = Select[ $pendingEdits, TrueQ @ notebookFrontEnd[ "Open", #[ "Notebook" ] ] & ];
    If[ Length @ $pendingEdits >= $maxPendingEdits, dropEdits[ First @ $pendingEdits, None ] ];
    $pendingEdits[ windowID @ edits[ "Notebook" ] ] = edits;
    attachEditsBar[ edits, plan ]
);

keepEdits // endDefinition;


(* Before a turn (EvaluateChatInput): if it evaluates the chat input again that a proposal comes from (Regenerate), the
   edits of the answer that it replaces go. Known gap: edits that the user applied stay, as on 16.0. *)
undoTurnEdits // beginDefinition;

undoTurnEdits[ input_CellObject ] := Scan[
    Function[ edits,
        dropEdits[ edits, None ];
        If[ AssociationQ @ edits[ "Before" ], keepEdits[ edits[ "Before" ], editPlan @ edits[ "Before" ] ] ]
    ],
    Select[ Values @ $pendingEdits, cellUUID @ #[ "Input" ] === cellUUID @ input & ]
];

undoTurnEdits // endDefinition;


(* A proposal against its notebook as it is now: the sets of inPlaceSets, with
     "Changed"   without the cells that already read as proposed
     "Order"     the ExpressionUUIDs of the notebook's cells
     "OldCells"  the notebook's cells that are changed, moved or deleted
     "NewCells"  the cells to write
     "Outputs"   new output -> the deleted output that it replaces (replacedOutputs)
     "Left"      ExpressionUUID -> cell, for the cells whose edits are left out: those that the user changed (also locked)
                 or moved, as they are now, and those that are gone, as proposed
   A cell and its outputs (the generated cells right after it) are one unit:
   - If the edit of a cell is left out, what the proposal does to its outputs is too. So a cell also counts as edited if
     only its outputs were replaced.
   - If the user evaluated a cell since, which is no change of it, its newer outputs stand for the ones that it had: they go
     if the proposal replaces or deletes those, and else stay with the cell, also if it moves. *)
editPlan // beginDefinition;

editPlan[ edits_Association ] := Module[
    { objects, start, now, final, cells, was, outputs, will, has, merge, moved, offered, edited, read, left, sets, old, new },
    objects = cellObjects @ edits[ "Notebook" ];
    { start, now, final } = { Keys @ edits[ "Start" ], Keys @ objects, edits[ "Final" ] };
    cells   = <| edits[ "Left" ], edits[ "Start" ], edits[ "Cells" ], readByUUID[ objects, Complement[ now, start ] ] |>;
    (* The units, as cell -> its outputs: when the copy was made, now, and as proposed *)
    { was, outputs, will } = Function[ uuids, Association[ First @ # -> Rest @ # & /@ Split[ uuids, generatedCellQ @ cells @ #2 & ] ] ] /@ { start, now, final };
    (* The outputs that a cell has now: the old ones that are still there, and newer ones *)
    has     = Association @ KeyValueMap[
        #1 -> Join[ Select[ #2, KeyExistsQ[ objects, # ] & ], Select[ Lookup[ outputs, #1, { } ], ! KeyExistsQ[ edits[ "Start" ], # ] & ] ] &,
        was
    ];
    (* What makes the notebook the proposed one, where the cells of kept, and those whose outputs the proposal leaves alone,
       have the outputs that they have now. Nothing happens to the units of alone, and to an output that was to go to a
       cell of kept. *)
    merge   = Function[ { kept, alone }, With[
        { order = DeleteDuplicates @ Flatten @ KeyValueMap[ { #1, If[ MemberQ[ kept, #1 ] || Lookup[ was, #1 ] === #2, has @ #1, #2 ] } &, will ] },
        inPlaceSets[
            now, Union[ start, Flatten @ Values @ has ], order, Complement[ Keys @ edits[ "Cells" ], kept ],
            Join[ Flatten[ { #, Lookup[ has, #, { } ] } & /@ alone ], Complement[ final, order ] ]
        ]
    ] ];
    moved   = inPlaceSets[ now, start, start, { } ][ "Moved" ]; (* by the user *)
    offered = merge[ { }, moved ][ "Moved" ];
    edited  = Select[ Keys @ was, (KeyExistsQ[ edits[ "Cells" ], # ] || MemberQ[ offered, # ] || was @ # =!= will @ #) && ! generatedCellQ @ cells @ # & ];
    read    = readByUUID[ objects, Intersection[ now, edited ] ];
    left    = Select[ edited, If[ KeyExistsQ[ read, # ], MemberQ[ moved, # ] || changedByUserQ[ edits, #, read @ # ], KeyExistsQ[ will, # ] ] & ];
    sets    = merge[ left, Join[ moved, Select[ left, MemberQ[ offered, # ] || ! KeyExistsQ[ will, # ] & ] ] ];
    old     = readByUUID[ objects, Join[ sets[ "Changed" ], sets[ "Moved" ], sets[ "Deleted" ] ] ];
    new     = <| KeyTake[ old, sets[ "Moved" ] ], KeyDrop[ edits[ "Cells" ], left ] |>;
    <|
        sets,
        "Changed"  -> Select[ sets[ "Changed" ], ! sameContentQ[ old @ #, new @ # ] & ],
        "Order"    -> now,
        "OldCells" -> old,
        "NewCells" -> new,
        "Outputs"  -> replacedOutputs[ now, sets, <| old, new |> ],
        "Left"     -> AssociationMap[ Lookup[ read, #, cells @ # ] &, DeleteDuplicates @ Join[ Keys @ edits[ "Left" ], left ] ]
    |>
];

editPlan // endDefinition;


(* Whether the user changed a cell since the copy was made, unless to what the proposal makes of it *)
changedByUserQ // beginDefinition;
changedByUserQ[ edits_Association, uuid_, cell_Cell ] := NoneTrue[ Lookup[ Lookup[ edits, { "Start", "Cells" } ], uuid, Nothing ], sameContentQ[ cell, # ] & ];
changedByUserQ // endDefinition;


(* An evaluation deletes the outputs of a cell and inserts new ones after it. For the user, who sees the two as one
   changed cell, they are paired in their order: the deleted outputs right after a cell, and the new ones in the run that
   comes after the same cell. *)
replacedOutputs // beginDefinition;

replacedOutputs[ order_List, sets_Association, cells_Association ] := Association @ Cases[
    sets[ "Runs" ],
    { anchor_String, "After", run_ } :> Module[ { next, outputs, old, new },
        next    = Rest @ Drop[ order, LengthWhile[ order, # =!= anchor & ] ];
        outputs = Select[ #, MatchQ[ cells @ #, Cell[ _, "Output", ___ ] ] & ] &;
        old     = outputs @ TakeWhile[ next, MemberQ[ sets[ "Deleted" ], # ] & ];
        new     = outputs @ Select[ run, MemberQ[ sets[ "New" ], # ] & ];
        Thread[ Take[ new, UpTo @ Length @ old ] -> Take[ old, UpTo @ Length @ new ] ]
    ]
];

replacedOutputs // endDefinition;


emptyPlanQ // beginDefinition;
emptyPlanQ[ plan_Association ] := Join @@ Lookup[ plan, { "Changed", "Deleted", "Runs" } ] === { } && plan[ "Left" ] === <| |>;
emptyPlanQ // endDefinition;


(* Whether two cells differ only in what changes when a cell is written, evaluated or drawn *)
sameContentQ // beginDefinition;
sameContentQ[ a_Cell, b_Cell ] := SameQ @@ DeleteCases[ { a, b }, (ExpressionUUID | CellChangeTimes | CellLabel | ImageSizeCache) -> _, Infinity ];
sameContentQ // endDefinition;


(* The writes of a plan, as notebookFrontEnd[ "Write", ... ] takes them. A moved cell goes before it is inserted again,
   since both have the same ExpressionUUID. *)
editWrites // beginDefinition;

editWrites[ plan_Association ] := With[ { cell = withUUID[ plan[ "NewCells", # ], # ] & },
    DeleteCases[
        Join[
            { { "Delete", plan[ "Moved" ] } },
            { "Insert", #1, #2, cell /@ #3 } & @@@ plan[ "Runs" ],
            { "Replace", #, cell @ # } & /@ plan[ "Changed" ],
            { { "Delete", plan[ "Deleted" ] } }
        ],
        { "Delete", { } }
    ]
];

editWrites // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*writeVisible*)

(* Applies writes to the user's notebook, in one list of packets that leave the selection and the scroll position alone.
   Only for a button of the bar, see the start of this file. *)
writeVisible // beginDefinition;

writeVisible[ nb_NotebookObject, writes_List ] := Module[ { objects, groups, now },
    objects = cellObjects @ nb;
    groups  = closedGroups @ objects;
    FrontEndExecute @ Flatten @ Replace[
        writes,
        {
            { "Delete", uuids_ } :>
                ({ unlockPacket @ objects @ #, FrontEnd`NotebookDelete[ objects @ #, AutoScroll -> False ] } & /@ uuids),
            { "Replace", uuid_, cell_ } :>
                { unlockPacket @ objects @ uuid, FrontEnd`NotebookWrite[ objects @ uuid, { cell }, None, AutoScroll -> False ] },
            { "Insert", None, _, cells_ } :> {
                FrontEnd`SelectionMove[ nb, After, Notebook, AutoScroll -> False ],
                FrontEnd`NotebookWrite[ nb, cells, None, AutoScroll -> False ]
            },
            { "Insert", anchor_, side_, cells_ } :>
                FrontEnd`NotebookWrite[ NotebookLocationSpecifier[ objects @ anchor, side ], cells, None, AutoScroll -> False ]
        },
        { 1 }
    ];
    (* A write in a closed group opens it. A second list, with the CellObjects that the writes left: *)
    If[ groups =!= <| |>,
        now = cellObjects @ nb;
        FrontEndExecute @ KeyValueMap[ FrontEnd`Value @ FEPrivate`SetCellGroupOpen[ now @ #1, #2 ] &, KeyTake[ groups, Keys @ now ] ]
    ];
];

writeVisible // endDefinition;


(* The cell groups that are not open, as the ExpressionUUID of their first cell -> Closed or { the cells shown }. The
   front end gives every cell the state of its innermost group. *)
closedGroups // beginDefinition;

closedGroups[ <| |> ] := <| |>;

closedGroups[ objects_Association ] := With[
    { states = Select[ AssociationThread[ Keys @ objects -> AbsoluteCurrentValue[ Values @ objects, "CellGroupOpen" ] ], MatchQ[ Closed | { __ } ] ] },
    If[ states === <| |>,
        <| |>,
        Pick[ states, Lookup[ Developer`CellInformation @ Lookup[ objects, Keys @ states ], "FirstCellInGroup" ] ]
    ]
];

closedGroups // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*replayEdits*)

(* The proposal of the running chat for a notebook, or for what resolveNotebook gives. None if there is none, also for the
   handle of a snapshot, which has the edits already. *)
chatEdits // beginDefinition;

chatEdits[ nb_NotebookObject ] :=
    Replace[ $pendingEdits @ windowID @ nb, Except[ KeyValuePattern[ "Chat" -> currentChat[ ] ] ] -> None ];

chatEdits[ KeyValuePattern[ "Source" -> nb_NotebookObject ] ] := chatEdits @ nb;
chatEdits[ _ ] := None;

chatEdits // endDefinition;


(* Writes a proposal into a new copy of its notebook (newSnapshot), so that the chat goes on from its edits, and gives the
   record of the copy. The end of the turn then offers all of them together, so the proposal and its bar go. *)
replayEdits // beginDefinition;

replayEdits[ edits_Association, record_Association ] := With[ { handle = record[ "Name" ], plan = editPlan @ edits },
    If[ notebookFrontEnd[ "Write", record[ "Notebook" ], editWrites @ plan ] === $Failed,
        closeSnapshot @ handle;
        toolError[ "Your earlier edits of `1`, which the user has not applied yet, could not be read. Nothing was written.", notebookLabel @ record ]
    ];
    dropEdits[ edits, None, Keys @ plan[ "Left" ] ];
    addUserChangesNote @ editNote[ edits, "Waiting", Keys @ plan[ "Left" ] ];
    $snapshots[ handle ] = <|
        record,
        "Edits"  -> Complement[ Keys @ edits[ "Cells" ], Keys @ plan[ "Left" ] ],
        "Left"   -> plan[ "Left" ],
        "Before" -> <| edits, "Before" -> None |>
    |>
];

replayEdits // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Apply and Discard*)

(* The buttons of the bar and of the review window. A button of an earlier bar (another "Serial") does nothing: a click
   during a turn is only evaluated when the turn ends, which can have replaced the proposal. A review window without a
   proposal (the kernel quit) goes. *)
notebookEditsAction // beginDefinition;

notebookEditsAction[ action_String, window_, serial_String ] := Replace[
    $pendingEdits @ window,
    {
        edits: KeyValuePattern[ "Serial" -> serial ] :> notebookEditsAction[ action, edits ],
        _ :> If[ CurrentValue[ EvaluationNotebook[ ], WindowFrame ] === "ModelessDialog", NotebookClose @ EvaluationNotebook[ ] ]
    }
];

notebookEditsAction[ "Apply", edits_Association ] := Module[ { plan, writes, left, how },
    plan   = editPlan @ edits;
    writes = editWrites @ plan;
    left   = plan[ "Left" ];
    how    = Which[
        writes === { } && left =!= <| |>, "NotApplied",
        autoApplyEditsQ @ edits[ "Notebook" ], "AutoApplied",
        True, "Applied"
    ];
    writeVisible[ edits[ "Notebook" ], writes ];
    dropEdits[ edits, how, Keys @ left ];
    If[ left =!= <| |>, attachBar[ edits[ "Notebook" ], leftOutNotice[ how, left ], { "MouseClickOutside" } ] ]
];

(* Presses the bar's Apply (see the start of this file) *)
notebookEditsAction[ "ReviewApply", edits_Association ] := With[ { nb = edits[ "Notebook" ] },
    Replace[
        editsBars @ nb,
        {
            { bar_CellObject } :> (
                (* Ctrl+Z should then reach the notebook. A click during a turn is evaluated when the turn ends: if the
                   user has gone on in another window by then, that one keeps the keyboard. *)
                If[ SelectedNotebook[ ] === EvaluationNotebook[ ], SetSelectedNotebook @ nb ];
                pressButton[ nb, bar, "NotebookEditsApply" ]
            ),
            (* the notebook was closed *)
            _ :> dropEdits[ edits, None ]
        }
    ]
];

notebookEditsAction[ "Discard", edits_Association ] := dropEdits[ edits, "Discarded", Keys @ edits[ "Cells" ] ];

notebookEditsAction[ "Review", edits_Association ] := With[ { plan = editPlan @ edits },
    Quiet @ NotebookClose @ edits[ "Review" ];
    attachEditsBar[ edits, plan ]; (* with the numbers as they are now *)
    $pendingEdits[[ Key @ windowID @ edits[ "Notebook" ], "Review" ]] = reviewWindow[ edits, plan ]
];

notebookEditsAction // endDefinition;


(* Forgets a proposal, removes its bar and its review window, and notes for the model how it ended (editNote), or
   nothing for None. The model has to read the given cells again: those that it has only seen as it proposed them. *)
dropEdits // beginDefinition;

dropEdits[ edits_Association, how_ ] := dropEdits[ edits, how, { } ];

dropEdits[ edits_Association, how_, unseen_List ] := With[ { window = windowID @ edits[ "Notebook" ] },
    KeyDropFrom[ $pendingEdits, window ];
    removeEditsBar @ edits[ "Notebook" ];
    Quiet @ NotebookClose @ edits[ "Review" ];
    forgetCells[ { edits[ "Chat" ], edits[ "Notebook" ] }, unseen ];
    If[ StringQ @ how,
        $editNotes = KeyDrop[ $editNotes, { { edits[ "Chat" ], window } } ];
        $editNotes = Append[
            Take[ $editNotes, -Min[ Length @ $editNotes, $maxPendingEdits - 1 ] ],
            { edits[ "Chat" ], window } -> editNote[ edits, how, If[ how === "Discarded", { }, unseen ] ]
        ]
    ]
];

dropEdits // endDefinition;


forgetCells // beginDefinition;

forgetCells[ key_List, uuids_List ] := Replace[
    $cellTables @ key,
    table_Association :> With[ { ids = DeleteMissing @ Lookup[ table[ "IDs" ], uuids ] },
        $cellTables[ key ] = <| table, "Seen" -> Complement[ table[ "Seen" ], ids ], "Originals" -> KeyDrop[ table[ "Originals" ], ids ] |>
    ]
];

forgetCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*What the Model Is Told*)

(* What the result of the running call starts with (toolResult) *)
addUserChangesNote // beginDefinition;
addUserChangesNote[ note_String ] := $userChangesNote = StringTrim[ $userChangesNote <> "\n\n" <> note ];
addUserChangesNote // endDefinition;


(* left are the ExpressionUUIDs of the cells whose edits were left out *)
editNote // beginDefinition;

editNote[ edits_Association, how_String, left_List ] := StringJoin[
    "Notebook ", edits[ "ID" ], ": ", $editNoteTexts @ how,
    If[ left === { },
        "",
        With[ { ids = Lookup[ Lookup[ $cellTables, Key @ { edits[ "Chat" ], edits[ "Notebook" ] }, <| |> ], "IDs", <| |> ] },
            " Your earlier edits of " <> StringRiffle[ Lookup[ ids, left, "a cell" ], ", " ] <>
                " were left out, because the user changed, moved or deleted these cells. Read them again before you edit them."
        ]
    ]
];

editNote // endDefinition;

$editNoteTexts = <|
    "Waiting"     -> "The user has not applied your earlier edits yet. The tools show the notebook with them.",
    "Applied"     -> "The user applied the edits of your earlier turn. New edits wait for the user again.",
    "AutoApplied" -> "The edits of your earlier turn were applied.",
    "NotApplied"  -> "None of the edits of your earlier turn were applied.",
    "Discarded"   -> "The user discarded the edits of your earlier turn. The notebook is as it was. Don't make these changes again unless the user asks for them."
|>;


(* The text that a writing tool gives (withSnapshot). After edits of an open notebook it says first that they wait, or
   that they are applied after the turn if they are approved. *)
withWaitingText // beginDefinition;

withWaitingText[ handle_String, text_String ] := Replace[
    $snapshots @ handle,
    {
        KeyValuePattern @ { "Source" -> nb_NotebookObject, "Edits" -> _List } :> If[
            autoApplyEditsQ @ nb,
            "The user lets your edits of this notebook be applied without review: they are applied when your turn ends, unless the user stops it. With your edits:\n\n",
            "Proposed to the user, who applies or discards your edits after your turn. The notebook has not changed yet: say so in your reply. With your edits:\n\n"
        ] <> text,
        _ :> text
    }
];

withWaitingText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*The Bar*)

(* A text of the bar or the review window, with its slots filled in. They don't outlive the session, so plain strings do.
   In English if the front end doesn't have the text (frontEndText). *)
editsText // beginDefinition;

editsText[ name_String, values___ ] := TemplateApply[ frontEndText[ "NotebookEdits" <> name ], { values } ];

editsText // endDefinition;


editsBars // beginDefinition;
editsBars[ nb_NotebookObject ] := Cells[ nb, AttachedCell -> True, CellTags -> $editsBarTag ];
editsBars // endDefinition;


removeEditsBar // beginDefinition;
removeEditsBar[ nb_NotebookObject ] := NotebookDelete @ editsBars @ nb;
removeEditsBar // endDefinition;


attachEditsBar // beginDefinition;

attachEditsBar[ edits_Association, plan_Association ] := (
    removeEditsBar @ edits[ "Notebook" ];
    attachBar[ edits[ "Notebook" ], editsBar[ edits, plan ], { "EvaluatorQuit" }, CellTags -> $editsBarTag, Evaluator -> edits[ "Evaluator" ] ]
);

attachEditsBar // endDefinition;


(* A frame at the top right of a notebook *)
attachBar // beginDefinition;

attachBar[ nb_NotebookObject, rows_List, conditions_List, options___ ] := AttachCell[
    nb,
    Cell[
        BoxData @ ToBoxes @ Framed[
            Column[ rows, Spacings -> { 0, 0.7 } ],
            Background     -> color @ "Gray100_15",
            BaseStyle      -> { FontFamily -> "Source Sans Pro", FontSize -> 12, FontColor -> color @ "Gray39_72" },
            FrameMargins   -> { { 12, 12 }, { 10, 8 } },
            FrameStyle     -> color @ "Blue_A3C9F2_5F88B8",
            RoundingRadius -> 4
        ],
        Magnification -> 1,
        options
    ],
    { Right, Top }, { -20, -8 }, { Right, Top },
    RemovalConditions -> conditions
];

attachBar // endDefinition;


barTitle // beginDefinition;
barTitle[ text_String ] := Style[ text, FontWeight -> "DemiBold", FontSize -> 14, FontColor -> color @ "Gray20_94" ];
barTitle // endDefinition;


editsBar // beginDefinition;

editsBar[ edits_Association, plan_Association ] := {
    barTitle @ editsText[ "Title" ],
    editsSummary @ plan,
    Row[
        {
            editsButton[ edits, "Review" -> "Review", False ],
            editsButton[ edits, "Discard" -> "Discard", False ],
            editsButton[ edits, "Apply" -> "Apply", True ],
            approvalMenu[ edits[ "Notebook" ], editsButtonFace[ #, False ] & ]
        },
        Spacer[ 6 ]
    ]
};

editsBar // endDefinition;


editsSummary // beginDefinition;

editsSummary[ plan_Association ] := With[ { n = Length /@ plan },
    Column @ {
        editsText[
            "SummaryTemplate",
            n[ "Changed" ] + n[ "Moved" ] + n[ "Outputs" ],
            n[ "New" ] - n[ "Outputs" ],
            n[ "Deleted" ] - n[ "Outputs" ]
        ],
        If[ n[ "Left" ] === 0, Nothing, editsText[ "LeftOutTemplate", n[ "Left" ] ] ]
    }
];

editsSummary // endDefinition;


(* After Apply ("Applied" or "AutoApplied", or "NotApplied" if nothing was left to apply), until the next click: the
   cells whose edits were left out *)
leftOutNotice // beginDefinition;

leftOutNotice[ how_String, left_Association ] := {
    barTitle @ editsText @ If[ how === "NotApplied", "NotApplied", "PartlyApplied" ],
    editsText[ "LeftOutTemplate", Length @ left ],
    Splice[ preview @ cellBody @ cellText[ #, $cellLength ] & /@ Take[ Values @ left, UpTo[ 5 ] ] ],
    If[ Length @ left > 5, "...", Nothing ]
};

leftOutNotice // endDefinition;


(* The buttons evaluate in the chat's kernel, which has the proposal, whatever evaluator the notebook has. That is the
   evaluator of the chat's cell: the sidebar cell has one of its own, which can differ from its notebook's. "Queued": the
   writes must not be cut off after the 5 seconds of a preemptive evaluation. Known gap: a click during a turn waits for
   the end of the turn without a sign. *)
editsButton // beginDefinition;

editsButton[ edits_Association, action_String -> name_String, default_ ] := With[
    { label = editsText @ name, window = windowID @ edits[ "Notebook" ], serial = edits[ "Serial" ], evaluator = edits[ "Evaluator" ] },
    Tooltip[
        Button[
            editsButtonFace[ label, default ],
            Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "NotebookEdits", action, window, serial ],
            Appearance -> "Suppressed",
            BoxID      -> "NotebookEdits" <> action,
            Evaluator  -> evaluator,
            Method     -> "Queued"
        ],
        editsText[ name <> "Tooltip" ]
    ]
];

editsButton // endDefinition;


(* How a button of the bar looks, also the label of its menu (approvalMenu) *)
editsButtonFace // beginDefinition;

editsButtonFace[ label_, default_ ] := Mouseover[
    editsButtonLabel[ label, If[ default, color @ "Red_DD1100_EE1F22", color @ "Gray90_33" ], default ],
    editsButtonLabel[ label, If[ default, color @ "Red_ED6541_A72F1E", color @ "Gray82_46" ], default ]
];

editsButtonFace // endDefinition;


editsButtonLabel // beginDefinition;

editsButtonLabel[ label_, background_, default_ ] := Framed[
    Style[ label, FontColor -> If[ default, White, color @ "Gray20_94" ], FontWeight -> If[ default, "DemiBold", Plain ] ],
    Background     -> background,
    FrameMargins   -> { { 10, 10 }, { 4, 4 } },
    FrameStyle     -> None,
    RoundingRadius -> 3
];

editsButtonLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*The Review Window*)

(* The changes of a plan in the order of the notebook, each with its old cell on red and its new cell on green, in a
   read-only window with the buttons for the decision. Its WindowFrame keeps it out of the notebooks of chats
   ($exclusionTests in ChatModes/Context.wl). It opens below the bar. *)
reviewWindow // beginDefinition;

reviewWindow[ edits_Association, plan_Association ] := CreateDocument[
    Flatten @ reviewCells[ plan, edits[ "Cells" ] ],
    Sequence @@ Options[ edits[ "Notebook" ], { StyleDefinitions } ],
    AutoStyleOptions       -> { "HighlightSyntaxErrors" -> False },
    CellGrouping           -> Manual,
    CellInsertionPointCell -> None,
    DockedCells            -> Cell[
        BoxData @ ToBoxes @ Grid[
            { {
                editsButton[ edits, "Discard" -> "Discard", False ],
                editsButton[ edits, "ReviewApply" -> "Apply", True ],
                editsSummary @ plan
            } },
            Alignment -> { Left, Center },
            Spacings  -> { 1, 0 }
        ],
        "Text",
        CellFrame   -> False,
        CellMargins -> { { 14, 14 }, { 8, 8 } },
        FontColor   -> color @ "Gray39_72",
        FontFamily  -> "Source Sans Pro",
        FontSize    -> 12
    ],
    Editable               -> False,
    Evaluatable            -> False,
    Saveable               -> False,
    ShowCellBracket        -> False,
    WindowElements         -> { "VerticalScrollBar" },
    WindowFrame            -> "ModelessDialog",
    WindowFrameElements    -> { "CloseBox", "ResizeArea" },
    WindowMargins          -> {
        { AbsoluteCurrentValue[ edits[ "Notebook" ], { WindowMargins, 1, 1 } ], Automatic },
        { Automatic, AbsoluteCurrentValue[ edits[ "Notebook" ], { WindowMargins, 2, 2 } ] + 185 }
    },
    WindowSize             -> { 620, 420 },
    WindowTitle            -> editsText[ "ReviewTitleTemplate", edits[ "Title" ] ],
    WindowToolbars         -> { }
];

reviewWindow // endDefinition;


(* A run of moved and new cells comes next to its anchor (inPlaceSets), or alone in an empty notebook. proposed are the
   "Cells" of the proposal, for those whose edits are left out. *)
reviewCells // beginDefinition;

reviewCells[ plan_Association, proposed_Association ] := Module[ { changes, runs },
    changes = Join[
        Association @ KeyValueMap[ #1 -> reviewLeftOut[ MemberQ[ plan[ "Order" ], #1 ], #2, Lookup[ proposed, #1, #2 ] ] &, plan[ "Left" ] ],
        AssociationMap[ reviewChange[ "Changed", plan[ "OldCells", # ], plan[ "NewCells", # ] ] &, plan[ "Changed" ] ],
        AssociationMap[ reviewChange[ "Deleted", plan[ "OldCells", # ], None ] &, Complement[ plan[ "Deleted" ], Values @ plan[ "Outputs" ] ] ]
    ];
    runs = Association @ Cases[
        plan[ "Runs" ],
        { anchor_, side_, uuids_ } :> { anchor, side } -> Map[
            Which[
                KeyExistsQ[ plan[ "Outputs" ], # ], reviewChange[ "Changed", plan[ "OldCells", plan[ "Outputs", # ] ], plan[ "NewCells", # ] ],
                KeyExistsQ[ plan[ "OldCells" ], # ], reviewChange[ "Moved", plan[ "OldCells", # ], plan[ "NewCells", # ] ],
                True, reviewChange[ "Added", None, plan[ "NewCells", # ] ]
            ] &,
            uuids
        ]
    ];
    {
        Lookup[ changes, DeleteElements[ Keys @ plan[ "Left" ], plan[ "Order" ] ] ],
        Lookup[ runs, Key @ { None, "After" }, { } ],
        { Lookup[ runs, Key @ { #, "Before" }, { } ], Lookup[ changes, #, { } ], Lookup[ runs, Key @ { #, "After" }, { } ] } & /@ plan[ "Order" ]
    }
];

reviewCells // endDefinition;


(* A label and the cells of one change. A cell that only moves is shown once, at its new place. *)
reviewChange // beginDefinition;

reviewChange[ "Moved", old_Cell, new_Cell ] /; ! sameContentQ[ old, new ] := reviewChange[ "MovedAndChanged", old, new ];

reviewChange[ kind_String, old_, new_ ] := Flatten @ {
    reviewLabel[ kind, FirstCase[ { new, old }, Cell[ _, style_String, ___ ] :> style, "" ] ],
    Which[
        new === None, reviewCell[ old, "Old" ],
        old === None, reviewCell[ new, "New" ],
        sameContentQ[ old, new ], reviewCell[ new, None ],
        True, MapThread[ reviewCell, { markedCells[ old, new ], { "Old", "New" } } ]
    ]
};

reviewChange // endDefinition;


(* A cell whose edit is left out: the user's version, and below it the proposed one, not in the colors of a change. Of a
   cell that the user deleted there is only the proposed one. *)
reviewLeftOut // beginDefinition;

reviewLeftOut[ there: True|False, cell_Cell, proposed_Cell ] := Flatten @ {
    reviewLabel[
        If[ there, "LeftOut", "LeftOutDeleted" ],
        If[ there && ! sameContentQ[ cell, proposed ], editsText[ "LeftOutOrder" ], "" ]
    ],
    If[ sameContentQ[ cell, proposed ], reviewCell[ cell, None ], reviewCell[ #, None ] & /@ markedCells[ cell, proposed ] ]
};

reviewLeftOut // endDefinition;


(* kind is the name of its text *)
reviewLabel // beginDefinition;

reviewLabel[ kind_String, note_String ] := Cell[
    TextData @ {
        StyleBox[ editsText @ kind, FontWeight -> "DemiBold", FontColor -> Lookup[ $reviewLabelColors, kind, color @ "Blue_3383AC_58BBEA" ] ],
        "   " <> note
    },
    "Text",
    CellFrame       -> { { 0, 0 }, { 0, 1 } },
    CellFrameColor  -> color @ "Gray90_36",
    CellMargins     -> { { 14, 10 }, { 2, 14 } },
    FontColor       -> color @ "Gray54_71",
    FontFamily      -> "Source Sans Pro",
    FontSize        -> 11
];

reviewLabel // endDefinition;

$reviewLabelColors := <| "Added" -> $insertedColor, "Deleted" -> $deletedColor |>;

(* CellDiff's colors (Assets/CellDiff/CellDiffControlStyles.wl) *)
$deletedColor       = LightDarkSwitched[ RGBColor[ "#C62828" ], RGBColor[ "#FF8A80" ] ];
$insertedColor      = LightDarkSwitched[ RGBColor[ "#1B7F2A" ], RGBColor[ "#7CD992" ] ];
$deletedBackground  = LightDarkSwitched[ RGBColor[ "#FFF0F0" ], RGBColor[ "#39282C" ] ];
$insertedBackground = LightDarkSwitched[ RGBColor[ "#DAFFD8" ], RGBColor[ "#20372A" ] ];


(* A cell as the review shows it: without its ExpressionUUID, by which the front end could take it for the notebook's
   own cell, and on the color of its side *)
reviewCell // beginDefinition;

reviewCell[ cell_Cell, side_ ] := Join[
    DeleteCases[ cell, (ExpressionUUID | CellChangeTimes | CellTags | CellFrame | CellFrameColor | Background | CellOpen | InitializationCell) -> _ ],
    Replace[
        side,
        {
            "Old" :> Cell[ Background -> $deletedBackground, CellFrame -> { { 3, 0 }, { 0, 0 } }, CellFrameColor -> $deletedColor ],
            "New" :> Cell[ Background -> $insertedBackground, CellFrame -> { { 3, 0 }, { 0, 0 } }, CellFrameColor -> $insertedColor ],
            None  :> Cell[ CellFrame -> { { 3, 0 }, { 0, 0 } }, CellFrameColor -> color @ "Gray80_47" ]
        }
    ]
];

reviewCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Changed Words*)

(* The time to align two cells grows with the product of their numbers of parts: about 0.1 s for 3,000 words each *)
$maxMarkedParts = 10^7;

$deletedWordBackground  = LightDarkSwitched[ Hue[ 5/360, 0.26, 1.00 ], RGBColor[ "#63363D" ] ];
$insertedWordBackground = LightDarkSwitched[ Hue[ 125/360, 0.40, 0.98 ], RGBColor[ "#315C40" ] ];


(* A changed cell's old and new cell, with the parts marked that only one of them has. Cells that have nothing in common,
   that are long, or that hold something else than text or code stay as they are. *)
markedCells // beginDefinition;

markedCells[ old: Cell[ a_, a0___ ], new: Cell[ b_, b0___ ] ] := Replace[
    { cellParts @ a, cellParts @ b },
    {
        { { wrap_, p_List }, { wrap_, q_List } } /; Length @ p * Length @ q <= $maxMarkedParts :> With[ { runs = SequenceAlignment[ p, q ] },
            If[ FreeQ[ runs, { Except[ _List ], ___ }, { 1 } ],
                { old, new },
                { Cell[ wrap @ markedParts[ runs, 1, $deletedWordBackground ], a0 ], Cell[ wrap @ markedParts[ runs, 2, $insertedWordBackground ], b0 ] }
            ]
        ],
        _ :> { old, new }
    }
];

markedCells // endDefinition;


(* The content of a cell as the function that makes it of a list of parts, and the parts: the words of text with the
   white space after them, or the tokens of code. Any other box (a fraction, inline math) is one part. *)
cellParts // beginDefinition;
cellParts[ text_String ] := { TextData, textParts @ text };
cellParts[ TextData[ text_ ] ] := { TextData, Flatten[ Replace[ Flatten @ { text }, { s_String :> textParts @ s, box_ :> { box } }, { 1 } ], 1 ] };
cellParts[ BoxData[ boxes_ ] ] := { BoxData @* RowBox, boxParts @ boxes };
cellParts[ _ ] := None;
cellParts // endDefinition;

textParts // beginDefinition;
textParts[ text_String ] := StringCases[ text, RegularExpression[ "\\S+\\s*|\\s+" ] ];
textParts // endDefinition;

boxParts // beginDefinition;
boxParts[ RowBox[ boxes_List ] | boxes_List ] := Flatten[ boxParts /@ boxes, 1 ];
boxParts[ box_ ] := { box };
boxParts // endDefinition;


(* One side of an alignment as parts, where those that the other side lacks have the background *)
markedParts // beginDefinition;

markedParts[ runs_List, side: 1|2, background_ ] := Flatten[
    Replace[ runs, change: { _List, _List } :> (StyleBox[ #, Background -> background ] & /@ change[[ side ]]), { 1 } ],
    1
];

markedParts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
