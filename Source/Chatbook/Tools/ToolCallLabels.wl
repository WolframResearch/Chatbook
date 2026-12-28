(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Overview*)

(* Tool call labels: the model gives each call of some built-in tools a short title (e.g. "Plot the time series data"),
   which the tool call's header shows instead of "Using Wolfram Language Evaluator" (see makeToolCallBoxLabel0 in
   Formatting/ToolCalls.wl and toolCallLabel in Developer/Resources/Styles.wl). The "ToolCallLabels" base prompt tells
   the model how to write them.

   A tool's "LabelFunction" property says where its label comes from: Automatic for a label written by the model, for
   open-ended tools where it says what the call is for (e.g. WolframLanguageEvaluator and WebSearcher). Tools without
   it (None) show their default labels (defaultToolCallLabels), which say enough for tools with a narrow scope (e.g.
   DocumentationLookup), so the model isn't asked for one.

   The label is only added to what the model sees: the tool schemas and listings (labelledTool), the examples, and the
   text input of custom tools and the Simple tool method. The tools that are invoked don't have the parameter, so
   LLMFunctions leaves it out of the values that a tool's function gets, and the label is read from the tool request
   (toolCallLabels). *)

$toolCallLabelParameter = "label" -> <|
    "Interpreter" -> "String",
    "Help"        -> "Short title for this tool call, shown to the user",
    "Required"    -> False
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Definitions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolCallLabelsQ*)
(* Labels are only shown in tool call boxes, so they're left out for headless chats, unformatted output and exported
   configurations, which exclude the base prompt (see Settings.wl and GenerateLLMConfiguration). The "ToolCallLabels"
   setting excludes it too, which turns off the labels that the model writes, but not the default labels: *)
toolCallLabelsQ // beginDefinition;
toolCallLabelsQ[ ] := ! MemberQ[ $excludedBasePrompts, "ToolCallLabels" ];
toolCallLabelsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*labelledToolQ*)
labelledToolQ // beginDefinition;

(* Whether the model writes the labels of a tool's calls. The tool's own data, since toolData leaves out properties
   whose value is Automatic: *)
labelledToolQ[ $$llmToolH[ as_Association, ___ ] ] := labelledToolQ @ as;

(* A tool with a "label" parameter of its own can't have one for the label: *)
labelledToolQ[ as_Association ] := And[
    Lookup[ as, "LabelFunction" ] === Automatic,
    ! toolHasLabelParameterQ @ as
];

labelledToolQ[ _ ] := False;

labelledToolQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*labelledTool*)
labelledTool // beginDefinition;

(* Creating an LLMTool takes a few milliseconds and this runs for every request, so the last result for each tool name
   is kept (only tools with "LabelFunction" -> Automatic are labelled, so there is one entry for each of them): *)
(* Custom tools ("Parameters" -> None, see toCustomTool) get the label in their text input instead, which their
   description explains (customToolDescription): *)
labelledTool[ tool: $$llmToolH[ KeyValuePattern @ { "Name" -> name_String, "Parameters" -> { ___Rule } }, ___ ] ] /;
    toolCallLabelsQ[ ] && labelledToolQ @ tool :=
    With[ { cached = Lookup[ $labelledToolCache, name ] },
        If[ MatchQ[ cached, { _, _ } ] && First @ cached === tool,
            Last @ cached,
            Last[ $labelledToolCache[ name ] = { tool, makeLabelledTool @ tool } ]
        ]
    ];

labelledTool[ tool_ ] := tool;

labelledTool // endDefinition;

$labelledToolCache = <| |>;

(* Creating the labelled tools takes about 2.5 ms for each tool (about 25 ms for all of them), so the Notebook Assistant
   does it in its warm-up (initializeWorkspaceChat) instead of its first chat, whose tools are these same objects (its
   evaluator runs in the session, see sessionEvaluatorTool). Chat notebooks create the ones they use in their first
   request: *)
initializeToolCallLabels // beginDefinition;

initializeToolCallLabels[ ] := Block[ { $excludedBasePrompts = { } },
    labelledTool /@ Values @ <| $defaultChatTools, "WolframLanguageEvaluator" -> $sessionEvaluatorTool |>;
];

initializeToolCallLabels // endDefinition;


makeLabelledTool // beginDefinition;

(* The label comes first, so that models that keep the order of the schema (gpt-6.2-sol does, Claude Sonnet 5.5
   doesn't) write it before the other arguments, and it can be shown while they stream: *)
makeLabelledTool[ $$llmToolH[ as: KeyValuePattern[ "Parameters" -> params_List ], opts___ ] ] :=
    LLMTool[ <| as, "Parameters" -> Prepend[ params, $toolCallLabelParameter ] |>, opts ];

makeLabelledTool // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*simpleToolLabelPrompt*)
(* The Simple tool method gives the label on the line after the command (see parseSimpleToolCallParameterStrings). Its
   tool listing doesn't have the label, so this says which commands take one: *)
simpleToolLabelPrompt // beginDefinition;

simpleToolLabelPrompt[ ] :=
    If[ toolCallLabelsQ[ ],
        simpleToolLabelPrompt @ Select[ Values @ $selectedTools, labelledToolQ ],
        Nothing
    ];

simpleToolLabelPrompt[ { } ] := Nothing;

simpleToolLabelPrompt[ tools_List ] := StringJoin[
    "Write the label of a call of ",
    StringRiffle[ "/" <> toolShortName @ # & /@ tools, ", " ],
    " on the line after the command, after `label: `:\n\n",
    $simpleToolLabelExample
];

simpleToolLabelPrompt // endDefinition;

$simpleToolLabelExample = "\
/command
label: Plot the time series data
arg1
/exec";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reading Labels*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*takeToolCallLabel*)
(* Separates the label from the other parameter values, unless the tool has a "label" parameter of its own: *)
takeToolCallLabel // beginDefinition;

takeToolCallLabel[ tool_, params_Association ] /; toolHasLabelParameterQ @ tool :=
    { Missing[ "NotAvailable" ], params };

takeToolCallLabel[ tool_, params_Association ] :=
    { Lookup[ params, "label", Missing[ "NotAvailable" ] ], KeyDrop[ params, "label" ] };

takeToolCallLabel // endDefinition;


toolHasLabelParameterQ // beginDefinition;
toolHasLabelParameterQ[ tool: $$llmTool ] := toolHasLabelParameterQ @ toolData @ tool;
toolHasLabelParameterQ[ KeyValuePattern[ "Parameters" -> params: { ___Rule } ] ] := KeyExistsQ[ Association @ params, "label" ];
toolHasLabelParameterQ[ _ ] := False;
toolHasLabelParameterQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*requestToolCallLabel*)
requestToolCallLabel // beginDefinition;

requestToolCallLabel[ resp: HoldPattern[ _LLMToolResponse ] ] :=
    requestToolCallLabel @ resp[ "Request" ];

requestToolCallLabel[ req: HoldPattern[ _LLMToolRequest ] ] :=
    Replace[
        req[ "ParameterValues" ],
        {
            params: _List | _Association :> Lookup[ params, "label", Missing[ "NotAvailable" ] ],
            _ :> Missing[ "NotAvailable" ]
        }
    ];

requestToolCallLabel[ _ ] := Missing[ "NotAvailable" ];

requestToolCallLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*partialToolCallLabel*)
(* The label in the JSON arguments of a tool call that is only known as text: once its value is complete while they
   stream, or once they are complete (e.g. while the tool is evaluated). While they stream, only the start is searched,
   so the work for each refresh of the display doesn't grow with the length of the tool call (the label is the first
   parameter, so models that keep the order of the schema write it first): *)
partialToolCallLabel // beginDefinition;

partialToolCallLabel[ arguments_String, "Writing" ] :=
    partialToolCallLabel @ StringTake[ arguments, UpTo[ 2000 ] ];

partialToolCallLabel[ arguments_String, "Complete" ] :=
    partialToolCallLabel @ First[ StringSplit[ arguments, "ENDARGUMENTS", 2 ], arguments ];

partialToolCallLabel[ arguments_String ] :=
    First[
        StringCases[
            arguments,
            "\"label\"" ~~ WhitespaceCharacter... ~~ ":" ~~ WhitespaceCharacter... ~~
                json: ("\"" ~~ (("\\" ~~ _) | Except[ "\"" | "\\" ])... ~~ "\"") :>
                    Replace[ Quiet @ Developer`ReadRawJSONString[ "[" <> json <> "]" ], { { s_String } :> s, _ :> Missing[ "NotAvailable" ] } ],
            1
        ],
        Missing[ "NotAvailable" ]
    ];

partialToolCallLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*partialToolCallInfo*)
(* What a label function gets (see toolCallLabelFunctionLabels) from the JSON arguments of a tool call that is only
   known as text, e.g. while its tool is evaluated: the parameter values, once the arguments are complete. They're only
   read for tools with a label function: *)
partialToolCallInfo // beginDefinition;

partialToolCallInfo[ tool_, arguments_String, "Complete" ] /; toolLabelFunction @ tool =!= None :=
    Replace[
        Quiet @ Developer`ReadRawJSONString @ StringTrim @ First[
            StringCases[ arguments, Shortest[ json: ("{" ~~ ___ ~~ "}") ~~ WhitespaceCharacter... ~~ "ENDARGUMENTS" ] :> json, 1 ],
            StringDelete[ arguments, StartOfString ~~ Except[ "{" ]... ]
        ],
        {
            params_Association :> <| "Parameters" -> params |>,
            _ :> <| |>
        }
    ];

partialToolCallInfo[ _, _, _ ] := <| |>;

partialToolCallInfo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Displaying Labels*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolCallLabels*)
(* The header texts of a tool call, as { while in progress, when finished }: the label from the tool's label function,
   the model's label, or the tool's default labels. Tools without any show "Using <tool>" and "Used <tool>" instead. The
   state is "Writing" while the arguments are still being written, or "Complete". `info` has what's known about the
   call for a label function (see toolCallLabelFunctionLabels). The model's label is only shown for the tools that it's
   asked to label (labelledToolQ), and only while labels are used (toolCallLabelsQ), so one that it writes anyway (e.g.
   copied from earlier calls in the chat) doesn't replace their labels. A user tool's own "label" parameter is not a
   tool call label. *)
toolCallLabels // beginDefinition;

toolCallLabels[ tool_, label_ ] :=
    toolCallLabels[ tool, label, "Complete" ];

toolCallLabels[ tool_, label_, state_String ] :=
    toolCallLabels[ tool, label, state, <| |> ];

toolCallLabels[ tool_, label_, state_String, info_Association ] :=
    Replace[
        toolCallLabelFunctionLabels[ toolLabelFunction @ tool, tool, state, info ],
        _Missing :> With[ { clean = If[ StringQ @ label && labelledToolQ @ tool && toolCallLabelsQ[ ], cleanToolCallLabel @ label, "" ] },
            If[ clean === "", defaultToolCallLabels[ tool, state ], { clean, clean } ]
        ]
    ];

toolCallLabels // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolLabelFunction*)
(* A tool's "LabelFunction", if it's a function. The tool's own data, since toolData leaves out Automatic values: *)
toolLabelFunction // beginDefinition;
toolLabelFunction[ $$llmToolH[ as_Association, ___ ] ] := toolLabelFunction @ as;
toolLabelFunction[ as_Association ] := Replace[ Lookup[ as, "LabelFunction", None ], Automatic | _Missing -> None ];
toolLabelFunction[ _ ] := None;
toolLabelFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallLabelFunctionLabels*)
(* A tool's label function gives its labels from what's known about the call, such as the file that FileReader reads.
   It's applied to <| "Name" -> name, "Parameters" -> params |> once the arguments are complete, and with "Result" once
   the call is finished. Until then, the parameter values are as the model wrote them (strings with the Simple tool
   method, JSON values with the others), and the interpreted values (LLMToolResponse's "InterpretedParameterValues")
   after that. A finished call whose response is no longer known (e.g. in another kernel session) has only the values
   as written. It gives { in progress, finished }, or one label for
   both, or anything else for the tool's default labels (e.g. for a call that has no file name yet).

   A call in progress gets its labels once, right before its tool is evaluated (runToolCallLabels), since a label
   function can look something up (e.g. the notebook tools find a notebook's title). The pending tool call shows them
   ($pendingToolCallLabels), and the streaming display shows the default labels until then, so the function doesn't
   run while the response streams (with the Service tool method, the arguments are complete before the tool is
   evaluated): *)
toolCallLabelFunctionLabels // beginDefinition;

toolCallLabelFunctionLabels[ None, _, _, _ ] :=
    Missing[ "NotAvailable" ];

toolCallLabelFunctionLabels[ function_, tool_, "Complete", info_Association ] := Which[
    KeyExistsQ[ info, "Result" ],
        applyLabelFunction[ function, tool, info ],
    TrueQ @ $pendingToolCall && $pendingToolCallLabels =!= None,
        $pendingToolCallLabels,
    TrueQ @ $dynamicText && ! TrueQ @ $pendingToolCall,
        Missing[ "NotAvailable" ],
    True,
        applyLabelFunction[ function, tool, info ]
];

toolCallLabelFunctionLabels[ _, _, _, _ ] :=
    Missing[ "NotAvailable" ];

toolCallLabelFunctionLabels // endDefinition;


applyLabelFunction // beginDefinition;

applyLabelFunction[ function_, tool_, info: KeyValuePattern[ "Parameters" -> _Association ] ] :=
    Replace[
        Quiet @ function @ <| "Name" -> toolName @ tool, info |>,
        {
            label_String? labelStringQ :> { label, label },
            labels: { _String? labelStringQ, _String? labelStringQ } :> labels,
            _ :> Missing[ "NotAvailable" ]
        }
    ];

applyLabelFunction[ _, _, _ ] :=
    Missing[ "NotAvailable" ];

applyLabelFunction // endDefinition;


labelStringQ[ label_String ] := StringLength @ StringTrim @ label > 0;
labelStringQ[ _ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*runToolCallLabels*)
(* The labels of a call of a tool with a label function, made once, before its pending tool call is written and its
   tool is evaluated (see toolEvaluation in SendChat.wl). The pending tool call shows them ($pendingToolCallLabels), and
   they're kept for the call's tool ID (keepToolCallLabels). A label function can depend on what's open at that time
   (e.g. the notebook tools name the notebook that a call works on, which may be closed or changed later), and give no
   labels for the finished call. Then the call is shown with these labels every time it's formatted again in this
   session: when it's finished, when the response is written again at its end (also after a stop), and when the chat is
   shown again from its messages (finishedToolCallLabels). There's at most one entry for each of the last
   $maxRunToolCallLabels calls: *)
runToolCallLabels // beginDefinition;

runToolCallLabels[ HoldPattern[ req_LLMToolRequest ] ] :=
    With[ { tool = getToolByName @ req[ "Name" ] },
        If[ toolLabelFunction @ tool === None,
            Missing[ "NotAvailable" ],
            toolCallLabelFunctionLabels[
                toolLabelFunction @ tool,
                tool,
                "Complete",
                <| "Parameters" -> Replace[ Association @ req[ "ParameterValues" ], Except[ _Association ] -> <| |> ] |>
            ]
        ]
    ];

runToolCallLabels[ _ ] := Missing[ "NotAvailable" ];

runToolCallLabels // endDefinition;


keepToolCallLabels // beginDefinition;

keepToolCallLabels[ id_String, labels: { _String, _String } ] := (
    If[ Length @ $runToolCallLabels >= $maxRunToolCallLabels, $runToolCallLabels = Rest @ $runToolCallLabels ];
    $runToolCallLabels[ id ] = labels
);

keepToolCallLabels[ _, _ ] := Null;

keepToolCallLabels // endDefinition;

$runToolCallLabels     = <| |>;
$maxRunToolCallLabels  = 100;
$pendingToolCallLabels = None;


(* The labels of a finished call: from the tool's label function with the response (its interpreted parameter values
   and its "Result"), else the ones that were made when its tool was evaluated, else the model's label or the tool's
   default labels (see toolCallLabels): *)
finishedToolCallLabels // beginDefinition;

finishedToolCallLabels[ id_String, resp_ ] :=
    With[
        {
            tool = resp[ "Tool" ],
            info = <| "Parameters" -> resp[ "InterpretedParameterValues" ], "Result" -> resp[ "Output" ] |>
        },
        Replace[
            toolCallLabelFunctionLabels[ toolLabelFunction @ tool, tool, "Complete", info ],
            _Missing :> Replace[
                Lookup[ $runToolCallLabels, id, Missing[ "NotAvailable" ] ],
                _Missing :> toolCallLabels[ tool, requestToolCallLabel @ resp, "Complete", info ]
            ]
        ]
    ];

finishedToolCallLabels // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*templatedToolCallLabels*)
(* The labels { in progress, finished } from text resources "FormattingToolLabelActive<name>Template" and
   "FormattingToolLabelDone<name>Template" (e.g. "Reading `1`" and "Read `1`") with `1` filled in, for label functions.
   Labels are plain strings, like the model's labels, so they're in the front end's language when the chat is made.
   Without a front end (e.g. headless tests), or for a resource that the front end doesn't have (it gets text resources
   from the installed Chatbook, which might be older than the one that's loaded), they're in English: *)
templatedToolCallLabels // beginDefinition;

templatedToolCallLabels[ name_String, value_String ] := {
    toolCallLabelTemplate[ "FormattingToolLabelActive" <> name <> "Template" ][ value ],
    toolCallLabelTemplate[ "FormattingToolLabelDone" <> name <> "Template" ][ value ]
};

templatedToolCallLabels // endDefinition;


(* There's one for each label template, so they're kept for the session: *)
toolCallLabelTemplate // beginDefinition;

toolCallLabelTemplate[ resource_String ] := toolCallLabelTemplate[ resource ] = StringTemplate @ Replace[
    Quiet @ FrontEndResource[ "ChatbookStrings", resource ],
    Except[ _String ] :> trPaclet @ resource
];

toolCallLabelTemplate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*leftTruncatedLabelValue*)
(* A value in a label, such as a file path, with its start left out if it's long, since its end says the most. It's
   short enough for the label to fit on one line in the sidebar and the Notebook Assistant window: *)
leftTruncatedLabelValue // beginDefinition;

leftTruncatedLabelValue[ value_String ] :=
    With[ { trimmed = StringTrim @ value },
        If[ StringLength @ trimmed > $maxToolCallLabelValueLength,
            "\[Ellipsis]" <> StringTake[ trimmed, -( $maxToolCallLabelValueLength - 1 ) ],
            trimmed
        ]
    ];

leftTruncatedLabelValue // endDefinition;

$maxToolCallLabelValueLength = 40;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cleanToolCallLabel*)
(* A label is a short line of plain text. Anything after the first line is left out, as are Markdown code and bold
   marks, and long labels are shortened, so that a model that doesn't follow the instructions can't fill the header: *)
cleanToolCallLabel // beginDefinition;

cleanToolCallLabel[ label_String ] :=
    Module[ { line },
        line = StringTrim @ First[ StringSplit[ label, "\n" ], "" ];
        line = StringTrim[
            StringReplace[ StringDelete[ line, "`" | "**" ], WhitespaceCharacter.. -> " " ],
            ("." | WhitespaceCharacter)..
        ];
        If[ StringLength @ line > $maxToolCallLabelLength,
            StringTrim @ StringTake[ line, $maxToolCallLabelLength - 1 ] <> "\[Ellipsis]",
            line
        ]
    ];

cleanToolCallLabel // endDefinition;

$maxToolCallLabelLength = 80;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*defaultToolCallLabels*)
(* The built-in tools have default labels, which are text resources, e.g. "FormattingToolLabelActiveWebSearcher"
   ("Searching the web") and "FormattingToolLabelDoneWebSearcher" ("Searched the web"). Tools with long arguments also
   have one for while these are written, e.g. "FormattingToolLabelWritingWolframLanguageEvaluator" ("Writing Wolfram
   Language code"): *)
$defaultToolCallLabelNames = {
    "ActivateSkill",
    "CloseNotebook",
    "CreateNotebook",
    "DocumentationLookup",
    "DocumentationSearcher",
    "EditInCell",
    "FileReader",
    "GetOutline",
    "ListNotebooks",
    "NotebookReader",
    "OpenNotebook",
    "ReadCells",
    "SearchNotebook",
    "WebFetcher",
    "WebImageSearcher",
    "WebSearcher",
    "WolframAlpha",
    "WolframLanguageEvaluator",
    "WriteCells"
};

$writingToolCallLabelNames = { "CreateNotebook", "WolframLanguageEvaluator" };

defaultToolCallLabels // beginDefinition;

defaultToolCallLabels[ tool: $$llmTool | _Association, state_String ] :=
    defaultToolCallLabels[ Lookup[ toolData @ tool, "Origin" ], toolName @ tool, state ];

defaultToolCallLabels[ "BuiltIn", name_String, state_String ] /; MemberQ[ $defaultToolCallLabelNames, name ] := {
    toolCallLabelResource @ If[ state === "Writing" && MemberQ[ $writingToolCallLabelNames, name ],
        "FormattingToolLabelWriting" <> name,
        "FormattingToolLabelActive" <> name
    ],
    toolCallLabelResource[ "FormattingToolLabelDone" <> name ]
};

defaultToolCallLabels[ ___ ] :=
    Missing[ "NotAvailable" ];

defaultToolCallLabels // endDefinition;

(* The resource without the Dynamic that tr gives, since the labels are kept in the tool call cell's tagging rules (see
   parseToolCallString in Formatting/ToolCalls.wl). The front end evaluates a Dynamic in them each time it formats the
   cell, and asks the kernel to do so. The Dynamic is added where the label is shown (see toolCallHeaderText): *)
toolCallLabelResource // beginDefinition;
toolCallLabelResource[ name_String ] := Replace[ tr @ name, Dynamic[ resource_ ] :> resource ];
toolCallLabelResource // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
