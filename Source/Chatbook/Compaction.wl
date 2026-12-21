(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Compaction`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* With the "ContextCompaction" setting enabled, the model is asked to summarize the conversation when it takes up too
   much of the context window, and later requests have the summary instead of what it covers. The size is checked before
   the first request of a turn (constructTurnMessages) and before the requests that follow tool calls
   (compactToolMessages).

   The request for the summary is the chat's own request with one more message at the end, so it can be read from the
   provider's prompt cache. The requests after it miss the cache once, and then start with the same summary every time.

   Only the messages that are sent change: the notebook and saved chats keep the whole conversation. The summary is in
   the "Compaction" record of a response, which is in the tagging rules of its output cell and has the part of the
   conversation that the summary covers:

       <| "Summary" -> "...", "After" -> None |>   everything up to the end of this response
       <| "Summary" -> "...", "After" -> id   |>   everything up to the result of this response's tool call with this ID,
                                                   except for the user's messages of the turn

   The last record of a conversation is the one that is used (compactedMessages). It's gone when its cell is deleted or
   evaluated again, and the conversation is then summarized again if it's still too long.

   A summary isn't updated when the user edits or deletes cells that it covers. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)

(* The conversation is summarized when it uses more than this share of the token budget. Tool definitions and the response
   also need room, and token counts are estimates, which can be too low by a third for some models: *)
$maxConversationShare = 1/2;

(* It's only summarized when that makes room for at least this share of the token budget, e.g. not again for each request
   if the user's current message is what takes up most of it: *)
$minReclaimedShare = 1/4;

$compactionTimeConstraint = 300;

$compactionPrompt = "\
The conversation above takes up too much of your context window, so it will be replaced with a summary that you write now. \
After that, you will only have the summary to continue from.

Use this format (always write the objective, and leave out other sections that don't apply):

## Objective
[One or two sentences about what the user is trying to accomplish]

## Requirements
- [Constraints, preferences and scope that the user has stated]

## Decisions
- [Decisions that were made, and why]

## Work State
### Completed
- [What has been done]
### Active
- [What is in progress]
### Blocked
- [What can't continue, and why]

## Next Steps
1. [What to do next, in order]

## Relevant Objects
- [Notebooks, cells, files, URLs, expression URIs, and Wolfram Language definitions that are needed to continue, with \
their exact names or identifiers and why they matter]

## Important Context
- [Results, facts and error messages that are needed to continue and can't easily be found again]

Rules:
- Summarize what the user and you said and did. Leave out your instructions and tool descriptions, since you will still \
have them. Documentation can be read again, so only include what matters for the next steps.
- If you have a tool that reads notebooks, the same goes for notebook content. Otherwise, include the code and results from \
the notebook that the user may still ask about.
- The conversation can't be read again. If the user may still want changes to something that is only in the conversation \
(e.g. a function that you wrote), include its latest version in full, in a code block.
- Name the skills that are still needed and say that they must be activated again, since their instructions will be gone.
- If the conversation starts with an earlier summary, yours replaces it. Keep what is still relevant and update the rest.
- Keep requests of the user that still need a response in their exact words. Leave out the ones that were answered.
- Write short single-line bullets. Keep code, names, numbers, and error messages exact.

Don't continue the conversation and don't use any tools. Only write the summary.";

$summaryTemplate = StringTemplate[ "\
<conversation-summary>
This summary replaces an earlier part of the conversation, which is no longer in your context. It is a record of what \
happened so far, not a new message from the user, who still sees the whole conversation.

`1`
</conversation-summary>" ];

(* The turn's messages from the user come before the summary: *)
$turnSummaryTemplate = StringTemplate[ "\
<conversation-summary>
This summary replaces an earlier part of the conversation, which is no longer in your context, including what you have \
already written and done in response to the user's latest message above. It is a record of what happened so far, not a new \
message from the user, who still sees the whole conversation. Continue your response from here, without repeating what is \
already done.

`1`
</conversation-summary>" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*contextCompactionQ*)
contextCompactionQ // beginDefinition;
(* Without prompt cache optimization, earlier messages are shortened instead (see "MaxCellStringLength"): *)
contextCompactionQ[ settings_? promptCacheOptimizationQ ] := TrueQ @ settings[ "ContextCompaction" ];
contextCompactionQ[ _ ] := False;
contextCompactionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Records*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*compactionRecord*)
(* The record that is written to the tagging rules of the turn's output cell (see makeReformattedCellTaggingRules): *)
compactionRecord // beginDefinition;
compactionRecord[ KeyValuePattern[ "Data" -> KeyValuePattern[ "Compaction" -> record_Association ] ] ] := record;
compactionRecord[ _ ] := Inherited;
compactionRecord // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*splitCompactedCells*)
(* Splits the cells of the chat history into the ones up to the last record and the ones after it: *)
splitCompactedCells // beginDefinition;

splitCompactedCells[ settings_? contextCompactionQ, { before___, cell_? compactedCellQ, after: Except[ _? compactedCellQ ]... } ] :=
    { { before, cell }, { after } };

splitCompactedCells[ settings_, cells_List ] :=
    { { }, cells };

splitCompactedCells // endDefinition;


compactedCellQ // beginDefinition;
compactedCellQ[ Cell[ __, TaggingRules -> KeyValuePattern[ "Compaction" -> _Association ], ___ ] ] := True;
compactedCellQ[ _ ] := False;
compactedCellQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Messages*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*compactedMessages*)
(* The messages of a request, with the summary in place of the part of the conversation that the last record covers: *)
compactedMessages // beginDefinition;

compactedMessages[
    settings_? contextCompactionQ,
    { before___, message_? compactedMessageQ, after: Except[ _? compactedMessageQ ]... }
] :=
    With[ { record = message[ "Compaction" ] },
        Join[
            If[ record[ "After" ] === None,
                systemMessages @ { before },
                Replace[ splitTurn @ { before }, { history_, turn_ } :> Join[ systemMessages @ history, turn ] ]
            ],
            { summaryMessage @ record },
            remainingMessages[ message, { after } ]
        ]
    ];

compactedMessages[ settings_, messages_List ] :=
    messages;

compactedMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*compactedMessageQ*)
(* A record only applies to the text with its tool call, which isn't the case after switching to another page of a tabbed
   output: *)
compactedMessageQ // beginDefinition;
compactedMessageQ[ KeyValuePattern[ "Compaction" -> KeyValuePattern[ "After" -> None ] ] ] := True;
compactedMessageQ[ message: KeyValuePattern[ "Compaction" -> _Association ] ] := ListQ @ remainingMessages[ message, { } ];
compactedMessageQ[ _ ] := False;
compactedMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*remainingMessages*)
(* What follows the summary: the rest of the response with the record, and the messages after it. When the summary was just
   written, the response ends with the tool call, and the messages after it are the tool call's result: *)
remainingMessages // beginDefinition;

remainingMessages[ message: KeyValuePattern @ { "Compaction" -> KeyValuePattern[ "After" -> id_String ], "Content" -> content_ }, after_ ] :=
    Replace[
        If[ StringQ @ content, StringPosition[ content, "\nENDRESULT(" <> id <> ")", 1 ], { } ],
        {
            { { _, end_ } } :> With[ { rest = StringTrim @ StringDrop[ content, end ] },
                If[ rest === "", after, Prepend[ after, <| KeyDrop[ message, "Compaction" ], "Content" -> rest |> ] ]
            ],
            _ :> If[ TrueQ @ message[ "ToolRequest" ], { }, None ]
        }
    ];

remainingMessages[ _, after_ ] :=
    after;

remainingMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*summaryMessage*)
summaryMessage // beginDefinition;

summaryMessage[ KeyValuePattern @ { "Summary" -> summary_String, "After" -> after_ } ] := <|
    "Role"      -> "User",
    "Content"   -> TemplateApply[ If[ after === None, $summaryTemplate, $turnSummaryTemplate ], { summary } ],
    "Temporary" -> True
|>;

summaryMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*systemMessages*)
(* The system prompt, and system messages that the user has added to the chat: *)
systemMessages // beginDefinition;
systemMessages[ messages_List ] := Cases[ messages, KeyValuePattern[ "Role" -> "System" ]? (! temporaryMessageQ @ # &) ];
systemMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*splitTurn*)
(* Splits messages into the ones up to the last response and the ones after it: *)
splitTurn // beginDefinition;
splitTurn[ { history___, response: KeyValuePattern[ "Role" -> "Assistant" ], turn: Except[ KeyValuePattern[ "Role" -> "Assistant" ] ]... } ] := { { history, response }, { turn } };
splitTurn[ turn_List ] := { { }, turn };
splitTurn // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Compaction*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*constructTurnMessages*)
(* The messages of the first request of a turn. If they are too long, the conversation before the turn is summarized, and
   the messages are constructed again, since the turn may need things that were only in the conversation that the summary
   replaces (e.g. the notebook context): *)
constructTurnMessages // beginDefinition;

constructTurnMessages[ settings_Association, cells_List ] := Enclose[
    Catch @ Module[ { messages, history, turn, cell, summary },
        messages = ConfirmMatch[ constructMessages[ settings, cells ], { __Association }, "Messages" ];
        { history, turn } = splitTurn @ messages;
        If[ ! compactionNeededQ[ settings, messages, Join[ systemMessages @ history, turn ] ], Throw @ messages ];

        cell = SelectFirst[ Reverse @ Most @ cells, chatOutputCellQ ];
        If[ ! MatchQ[ cell, _CellObject ], Throw @ messages ];

        summary = summarizeConversation[ settings, history ] // withApproximateProgress[ "CompactingConversation", 0.5 ];
        If[ ! StringQ @ summary,
            Sow[ <| "CompactionFailed" -> True |>, $chatDataTag ];
            Throw @ messages
        ];

        setCurrentValue[ cell, { TaggingRules, "Compaction" }, <| "Summary" -> summary, "After" -> None |> ];
        (* The first messages have used up the token budget: *)
        withTokenBudget[ settings, constructMessages[ settings, cells ] ]
    ],
    throwInternalFailure
];

constructTurnMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*compactToolMessages*)
(* Constructs the messages of a request that follows a tool call, and gives them with the settings for that request.
   The response so far is summarized with the rest of the conversation if the messages are too long. The settings have the
   record for the turn's later requests and for its output cell: *)
compactToolMessages // beginDefinition;
compactToolMessages // Attributes = { HoldFirst };

compactToolMessages[ container_Symbol, settings0_Association, cell_, first_List, { request_, results___ } ] := Enclose[
    Module[ { settings, withRecord, messages, record, summary },
        settings = settings0;
        withRecord = Join[ first, { <| request, If[ AssociationQ @ #, "Compaction" -> #, Nothing ] |>, results } ] &;
        messages = constructToolResponseMessages[ settings, withRecord @ compactionRecord @ settings ];
        record = <| "Summary" -> "", "After" -> lastToolCallID @ container[ "FullContent" ] |>;

        If[ compactionNeededQ[ settings, messages, compactedMessages[ settings, withRecord @ record ] ],
            summary = withActivityLabel[
                container,
                settings,
                cell,
                "ProgressTextCompactingConversation",
                summarizeConversation[ settings, messages ]
            ];
            If[ StringQ @ summary,
                record[ "Summary" ] = summary;
                settings[ "Data" ] = <| settings[ "Data" ], "Compaction" -> record |>;
                (* For StopChat, which writes the output cell with the settings of the cell: *)
                If[ MatchQ[ cell, _CellObject ],
                    setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "Data", "Compaction" }, record ]
                ];
                messages = constructToolResponseMessages[ settings, withRecord @ record ],
                settings[ "Data" ] = <| settings[ "Data" ], "CompactionFailed" -> True |>
            ]
        ];

        { settings, ConfirmMatch[ messages, { __Association }, "Messages" ] }
    ],
    throwInternalFailure
];

compactToolMessages // endDefinition;


lastToolCallID // beginDefinition;

lastToolCallID[ response_String ] :=
    Last[ StringCases[ response, "\nENDRESULT(" ~~ id: (LetterCharacter|DigitCharacter).. ~~ ")" :> id ], Missing[ ] ];

lastToolCallID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*compactionNeededQ*)
(* Whether the messages are too long and a summary would help, where `kept` are the messages that a summary doesn't replace.
   Counting tokens takes time, and is only needed when there are more bytes than tokens that fit (text in some languages
   has more tokens than characters): *)
compactionNeededQ // beginDefinition;

compactionNeededQ[ settings_? contextCompactionQ, messages_List, kept_List ] /; ! TrueQ @ $AutomaticAssistance :=
    Module[ { budget = makeTokenBudget @ settings, tokens },
        TrueQ @ And[
            budget < Infinity,
            ! TrueQ @ settings[ "Data", "CompactionFailed" ],
            Total[ utf8ByteCount /@ Cases[ Lookup[ messages, "Content" ], _String, Infinity ] ] > $maxConversationShare * budget,
            tokens = messageTokenCount[ settings, messages ];
            tokens > $maxConversationShare * budget,
            tokens - messageTokenCount[ settings, kept ] > $minReclaimedShare * budget
        ]
    ];

compactionNeededQ[ _, _List, _List ] := False;

compactionNeededQ // endDefinition;


utf8ByteCount // beginDefinition;
utf8ByteCount[ string_String ] := Length @ StringToByteArray @ string;
utf8ByteCount // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*summarizeConversation*)
(* The chat goes on without a summary if this fails, and it isn't tried again in the same turn. Text without the first
   heading isn't a summary, e.g. because the model continued the conversation: *)
summarizeConversation // beginDefinition;

summarizeConversation[ settings_Association, messages_List ] :=
    Module[ { request, text, summary },
        request = Append[ messages, <| "Role" -> "User", "Content" -> $compactionPrompt |> ];
        text    = requestChatText[ settings, request, $compactionTimeConstraint ];
        If[ StringQ @ text, logUsage[ settings, request, text ] ];
        summary = If[ StringQ @ text, StringTrim @ StringDelete[ text, "<think" ~~ Shortest[ ___ ] ~~ "</think>" ], "" ];
        If[ StringContainsQ[ summary, StartOfLine ~~ "## Objective" ], summary, None ]
    ] // LogChatTiming[ "CompactConversation" ];

summarizeConversation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
