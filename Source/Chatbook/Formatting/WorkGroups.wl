(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Overview*)

(* Runs of tool calls, thoughts and discarded material ("work") at the top level of a chat output are folded into one
   "ChatWorkGroup" cell, so that the text of the answer is easy to follow. The group is closed by default, and its header
   says how long the work took ("Worked for 7m 23s"). Whitespace between the blocks doesn't end a run, any other text does.

   The content of a group is a "ChatWorkGroupContent" cell with the formatted blocks and the line breaks between them,
   exactly as they would be without the group, so the output gives the model the same string (see the "ChatWorkGroup"
   rule in Serialization.wl). Consecutive blocks are one line break apart, however much whitespace the response has
   between them (see spaceWorkBlocks). Whitespace after the last block of a run is put after the group.

   The cell's boxes are its own (see workGroupBoxes), with templates only for the header and the Hide row (see
   Developer/Resources/Styles.wl): the front end doesn't write into a template slot that isn't shown, and blocks are
   written into the group while the response streams in a chat notebook (see SendChat.wl).

   The time a group took isn't part of the response, so it's given in $workGroupDurations, which has the number of seconds
   (or None) for each group of the response, in order. A group whose time isn't known says "Worked".

   Only finished output is grouped here. Groups are left out in the cloud, which doesn't use the templates of tool calls
   (see toolCallTemplateQ).

   While a response streams, the group that's in progress is written as a static part, and the blocks of the run are
   written into it (in a chat notebook) or shown in it by Dynamics (in the sidebar and the assistant window, see "Work
   Groups" in SendChat.wl). The work tokens at the start of the text that hasn't been written
   yet belong to that group: the main tail leaves them out ($workGroupMode "SkipLeading") and gives the label of the
   last one in $workGroupLabel, and the group's own inner tail shows only them ("OnlyLeading"). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Config*)

(* Whether the top level of the output that's being formatted gets groups (nested text, such as tool results and the
   contents of thoughts, never does, see reformatTextData0): *)
$workGroups := toolCallTemplateQ[ ];

(* The seconds that each group of the response took (None if not known): *)
$workGroupDurations = { };

(* How the top level is grouped while streaming (see the overview), or Automatic, and the label of the last work token
   that "SkipLeading" left out (None if it left out none): *)
$workGroupMode  = Automatic;
$workGroupLabel = None;

$$workToken        = _thoughtsOpener | _thinkingOpener | _inlineToolCallCell | _discardedMaterial;
$$whitespaceString = _String? (StringMatchQ[ WhitespaceCharacter... ]);
$$workCell         = Cell[ _, "InlineToolCall" | "FailedToolCall" | "ThoughtsOpener" | "DiscardedMaterial", ___ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workGroupMode*)

(* The grouping of the top level of the text that's being formatted: True (groups), False (none), "SkipLeading" or
   "OnlyLeading": *)
workGroupMode // beginDefinition;

workGroupMode[ ] := Which[
    MatchQ[ $workGroupMode, "SkipLeading"|"OnlyLeading" ], $workGroupMode,
    TrueQ @ $dynamicText, False,
    True, TrueQ @ $workGroups
];

workGroupMode // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Grouping*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*groupWorkTokens*)

(* Puts each run of work tokens (see $textDataFormatRules) in a workGroup with the seconds it took (see
   workGroupDuration), along with the whitespace between them. Whitespace after the last token of a run comes after the
   group. The times are only used if there's one for each group: a run that streamed as several groups (e.g. a tool call
   that failed, some text and the retry, which are discarded together) is one group here: *)
groupWorkTokens // beginDefinition;

groupWorkTokens[ parts_List, True ] :=
    Module[ { out, run, pending, count },
        out     = Internal`Bag[ ];
        run     = { };
        pending = { };
        count   = 0;
        Scan[
            Function[
                part,
                Which[
                    MatchQ[ part, $$workToken ],
                        run     = Join[ run, pending, { part } ];
                        pending = { },
                    MatchQ[ part, $$whitespaceString ] && run =!= { },
                        AppendTo[ pending, part ],
                    True,
                        If[ run =!= { }, Internal`StuffBag[ out, workGroup[ ++count, Sequence @@ run ] ] ];
                        Internal`StuffBag[ out, #, 1 ] & /@ { pending, { part } };
                        run     = { };
                        pending = { }
                ]
            ],
            parts
        ];
        If[ run =!= { }, Internal`StuffBag[ out, workGroup[ ++count, Sequence @@ run ] ] ];
        Internal`StuffBag[ out, pending, 1 ];
        With[ { known = ListQ @ $workGroupDurations && Length @ $workGroupDurations === count },
            Replace[
                Internal`BagPart[ out, All ],
                workGroup[ k_, tokens___ ] :> workGroup[ If[ known, workGroupDuration @ k, None ], tokens ],
                { 1 }
            ]
        ]
    ];

(* The main tail while a group is in progress (see the overview): *)
groupWorkTokens[ parts_List, "SkipLeading" ] :=
    With[ { split = splitLeadingWork @ parts },
        $workGroupLabel = Replace[ Last[ Cases[ First @ split, $$workToken ], None ], t: Except[ None ] :> workTokenLabel @ t ];
        Last @ split
    ];

(* The inner tail of the group that's in progress: *)
groupWorkTokens[ parts_List, "OnlyLeading" ] :=
    First @ splitLeadingWork @ parts;

groupWorkTokens[ parts_List, _ ] := parts;

groupWorkTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*splitLeadingWork*)

(* Gives { lead, rest }, where lead is the run of work tokens (or `work`, e.g. $$workCell for formatted items) at the
   start, with the whitespace before and between them, and rest is everything after it, starting with any whitespace
   after the run: *)
splitLeadingWork // beginDefinition;

splitLeadingWork[ parts_List, work_: $$workToken ] :=
    With[ { lead = Take[ parts, LengthWhile[ parts, MatchQ[ work | $$whitespaceString ] ] ] },
        (* The run ends with its last work token (lead has none if it's only whitespace): *)
        With[ { n = Length @ lead - LengthWhile[ Reverse @ lead, MatchQ[ $$whitespaceString ] ] },
            { Take[ parts, n ], Drop[ parts, n ] }
        ]
    ];

splitLeadingWork // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*formatWorkGroup*)

(* The group cell for the formatted tokens of a run, followed by the whitespace that's after the last block: *)
formatWorkGroup // beginDefinition;

formatWorkGroup[ seconds_, tokens___ ] :=
    Module[ { items, trailing },
        items = joinTextDataParts[ spaceWorkBlocks @ Flatten[ makeResultCell /@ { tokens } ], False ];
        { items, trailing } = splitTrailingWhitespace @ items;
        Flatten @ { makeWorkGroupCell[ items, seconds ], trailing }
    ];

formatWorkGroup // endDefinition;


(* Gives { items, whitespace }, where whitespace is the whitespace strings at the end of the items: *)
splitTrailingWhitespace // beginDefinition;

splitTrailingWhitespace[ items_List ] :=
    With[ { n = LengthWhile[ Reverse @ items, MatchQ[ $$whitespaceString ] ] },
        { Drop[ items, -n ], Take[ items, -n ] }
    ];

splitTrailingWhitespace // endDefinition;


workGroupDuration // beginDefinition;
workGroupDuration[ k_Integer ] := workGroupSeconds @ $workGroupDurations[[ k ]];
workGroupDuration // endDefinition;


(* The whole seconds that a group took, at least one (as thoughtsLabel does), or None if not known: *)
workGroupSeconds // beginDefinition;
workGroupSeconds[ seconds_? NumberQ ] := Max[ 1, Round @ seconds ];
workGroupSeconds[ _ ] := None;
workGroupSeconds // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*spaceWorkBlocks*)

(* Consecutive blocks in formatted items are one line break apart, however much whitespace (or none) the response has
   between them, which would otherwise show blank lines (GH#2045): e.g. the service's tool calls are separated by three
   line breaks ("ENDRESULT(id)\n\n" from appendToolResult in SendChat.wl, then "\nTOOLCALL: "), and a thought comes
   with one of its own (see makeResultCell0), before the text after "</think>", which usually starts with another one.
   This is done for the whole response, with and without groups (see reformatTextData0 and formatWorkGroup), and for
   the blocks that are written into a group while the response streams in place, however its whitespace was split into
   parts (see insertWorkItems in SendChat.wl). In practice, this only changes the output's string (see
   makeMessageContent) between consecutive tool calls, whose whitespace requests normalize (see
   normalizeToolCallWhitespace and rewriteServiceToolCalls in SendChat.wl): *)
spaceWorkBlocks // beginDefinition;

(* Most of the text that's formatted (e.g. the streaming display, for each chunk) has fewer than two blocks: *)
spaceWorkBlocks[ items_List ] /; Count[ items, $$workCell ] < 2 := items;

(* Each run of whitespace and each other item is given with the runs before and after it: *)
spaceWorkBlocks[ items_List ] :=
    With[ { runs = Split[ items, MatchQ[ { ## }, { $$whitespaceString, $$whitespaceString } ] & ] },
        Flatten[ MapThread[ spaceWorkRun, { runs, Most @ Prepend[ runs, { } ], Rest @ Append[ runs, { } ] } ], 1 ]
    ];

spaceWorkBlocks // endDefinition;


spaceWorkRun // beginDefinition;
spaceWorkRun[ { $$whitespaceString.. }, { $$workCell }, { $$workCell } ] := { "\n" };
spaceWorkRun[ run: { $$workCell }, _, { $$workCell } ] := Append[ run, "\n" ];
spaceWorkRun[ run_List, _, _ ] := run;
spaceWorkRun // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Group Cells*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeWorkGroupCell*)

(* A finished group with the formatted `items`, which took `seconds` (None if not known): *)
makeWorkGroupCell // beginDefinition;

makeWorkGroupCell[ items_List, seconds_ ] :=
    workGroupCell[ TemplateBox[ { seconds }, "ChatWorkGroupHeader" ], workGroupContentCell @ items ];

makeWorkGroupCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*joinWorkGroupItems*)

(* Joins adjacent strings in the items of a group, which are written in parts while the response streams: *)
joinWorkGroupItems // beginDefinition;
joinWorkGroupItems[ items_List ] := Flatten @ Replace[ SplitBy[ items, StringQ ], s: { __String } :> StringJoin @ s, { 1 } ];
joinWorkGroupItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workGroupContentCell*)
workGroupContentCell // beginDefinition;
workGroupContentCell[ items_List ] := Cell[ TextData @ items, "ChatWorkGroupContent", Background -> None ];
workGroupContentCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workGroupBoxes*)

(* The header, and below it the content and a Hide row, which are only shown while the group is open. The header template
   is "ChatWorkGroupHeader" for a finished group and "ChatWorkGroupActiveHeader" while it's in progress (see Styles.wl).
   A closed group's content is in a pane of no height. It isn't in a PaneSelectorBox: the front end doesn't support
   editing a pane that isn't shown (inline cells there get the positions of the pane that is), and blocks are written
   into the content of a chat notebook's output while the response streams. The front end lays out the content of a
   closed group, as it did when the blocks weren't folded, but the kernel doesn't format anything for it while it
   streams (see workGroupTailDynamicModule in SendChat.wl). The content is aligned at the top, since with the baseline it
   was moved down in the sidebar (as the thoughts were, see $thoughtsOpenView in Styles.wl): *)
workGroupBoxes // beginDefinition;

workGroupBoxes[ header_, content_ ] := GridBox[
    {
        { header },
        {
            PaneBox[
                GridBox[
                    { { content }, { TemplateBox[ { }, "ChatWorkGroupHide" ] } },
                    AutoDelete       -> False,
                    BaselinePosition -> { 1, 1 },
                    GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { Top, Baseline } },
                    GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
                    GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { 0.5, 0.5, 0 } }
                ],
                ImageSize -> Dynamic[
                    FEPrivate`If[
                        TrueQ @ CurrentValue[ EvaluationCell[ ], { TaggingRules, "WorkGroupOpen" } ],
                        Automatic,
                        { Automatic, 0 }
                    ],
                    Evaluator -> None
                ],
                ImageSizeAction -> "Clip"
            ]
        }
    },
    AutoDelete       -> False,
    BaselinePosition -> { 1, 1 },
    GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { Baseline, Top } },
    GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
    GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } },
    (* A closed group is as high as its header, as a tool call row is: *)
    RowMinHeight     -> 0
];

workGroupBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workGroupCell*)

(* A group in progress (see ensureWorkGroup in SendChat.wl): its `header` is a "ChatWorkGroupActiveHeader" template with a
   BoxID, so it can be replaced when the label changes and when the group is finished, or a Dynamic. Its `content` cell
   has no blocks yet: *)
workGroupCell // beginDefinition;

workGroupCell[ header_, content_Cell ] := Cell[
    BoxData @ workGroupBoxes[ header, content ],
    "ChatWorkGroup",
    Background -> None
];

workGroupCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Labels*)

(* The header of a group in progress shows the icon and label of its current block, as { iconName, label }, where
   iconName is a "ChatbookExpressions" resource (or None). *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workTokenLabel*)

(* The label of a work token, which may still be streaming: *)
workTokenLabel // beginDefinition;

workTokenLabel[ thinkingOpener[ thoughts_String, ___ ] ] :=
    { "ThoughtsIcon", Replace[ streamingThoughtsPreview @ thoughts, "" :> tr @ "FormattingThinkingActive" ] };

workTokenLabel[ thoughtsOpener[ thoughts_String, ___ ] ] :=
    { "ThoughtsIcon", Replace[ thoughtsPreview @ thoughts, "" :> tr @ "FormattingThinkingCompleteFallback" ] };

workTokenLabel[ inlineToolCallCell[ string_String ] ] :=
    workToolCallLabel[
        parseToolCallString @ string,
        If[ StringContainsQ[ string, "ENDRESULT" ], "FormattingToolUsedTemplate", "FormattingToolUsingTemplate" ]
    ];

workTokenLabel[ _discardedMaterial ] :=
    { None, tr @ "FormattingDiscardedMaterial" };

workTokenLabel // endDefinition;


workToolCallLabel // beginDefinition;

workToolCallLabel[ as_Association, template_String ] :=
    {
        "ToolIconCall" <> toolCallIconName @ as,
        toolCallHeaderText[ as, Lookup[ as, "DisplayName", Lookup[ as, "Name", "" ] ], template ]
    };

workToolCallLabel[ _, _ ] :=
    { "ToolIconCallGenericTool", tr @ "FormattingToolUsingLoading" };

workToolCallLabel // endDefinition;


(* The label of a tool call that's being evaluated (see writePendingToolCallInGroup in SendChat.wl). Its arguments are
   complete, even without the text that ends them (a stop token, e.g. "/exec"), so it shows the label of a running call
   (e.g. from the tool's label function) instead of the one for arguments that are being written: *)
pendingToolCallLabel // beginDefinition;
pendingToolCallLabel[ call_String ] := Block[ { $pendingToolCall = True }, workTokenLabel @ inlineToolCallCell @ call ];
pendingToolCallLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workCellLabel*)

(* The label of a formatted block (see makeResultCell0), or None if `item` isn't one: *)
workCellLabel // beginDefinition;

workCellLabel[ Cell[ BoxData[ TemplateBox[ { icon_String, name_, ___ }, "ChatToolCallPending", ___ ] ], "InlineToolCall", ___, TaggingRules -> tags_, ___ ] ] :=
    { "ToolIconCall" <> icon, toolCallHeaderText[ tags, name, "FormattingToolUsingTemplate" ] };

workCellLabel[ Cell[ BoxData[ TemplateBox[ { icon_String, name_, ___ }, "ChatToolCall", ___ ] ], "InlineToolCall", ___, TaggingRules -> tags_, ___ ] ] :=
    { "ToolIconCall" <> icon, toolCallHeaderText[ tags, name, "FormattingToolUsedTemplate" ] };

workCellLabel[ Cell[ _, "InlineToolCall" | "FailedToolCall", ___ ] ] :=
    { "ToolIconCallGenericTool", tr @ "FormattingToolUsingLoading" };

workCellLabel[ Cell[ BoxData[ TemplateBox[ { _, _, _, preview_ }, "ThoughtsOpener", ___ ] ], ___ ] ] :=
    { "ThoughtsIcon", RawBoxes @ preview };

workCellLabel[ Cell[ BoxData[ TemplateBox[ { _, label_, ___ }, "EmptyThoughts", ___ ] ], ___ ] ] :=
    { "ThoughtsIcon", RawBoxes @ label };

workCellLabel[ Cell[ _, "DiscardedMaterial", ___ ] ] :=
    { None, tr @ "FormattingDiscardedMaterial" };

workCellLabel[ _ ] := None;

workCellLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workLabelBoxes*)

(* The boxes of a label in a group's header. The icon takes the header's font color, as in the rows of tool calls (see
   toolCallIconPane in Styles.wl): *)
workLabelBoxes // beginDefinition;

workLabelBoxes[ { icon_String, label_ } ] := RowBox @ {
    PaneBox[
        DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", icon ][ CurrentValue[ FontColor ] ], Evaluator -> None ],
        Alignment        -> { Left, Center },
        BaselinePosition -> Scaled[ 0.27 ],
        ContentPadding   -> False,
        FrameMargins     -> { { 0, 0 }, { 0, 0 } },
        ImageMargins     -> { { 0, 2 }, { 2, 2 } },
        ImageSize        -> { 20, 20 },
        ImageSizeAction  -> "ShrinkToFit"
    ],
    "\[MediumSpace]",
    workLabelTextBoxes @ label
};

workLabelBoxes[ { None, label_ } ] := workLabelTextBoxes @ label;

workLabelBoxes[ None ] := ToBoxes @ tr @ "FormattingThinkingActive";

workLabelBoxes // endDefinition;


workLabelTextBoxes // beginDefinition;
workLabelTextBoxes[ RawBoxes[ boxes_ ] ] := boxes;
workLabelTextBoxes[ label_ ] := ToBoxes @ label;
workLabelTextBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*workGroupDurations*)

(* The seconds of each group in formatted output, in order (see makeReformattedCellTaggingRules in SendChat.wl): *)
workGroupDurations // beginDefinition;

workGroupDurations[ content_ ] := Cases[
    content,
    TemplateBox[ { seconds_ }, "ChatWorkGroupHeader", ___ ] :> seconds,
    Infinity
];

workGroupDurations // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
