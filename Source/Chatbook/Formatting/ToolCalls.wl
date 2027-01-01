(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`Common`"    ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineToolCall*)
inlineToolCall // beginDefinition;

inlineToolCall[ string_String ] :=
    inlineToolCall[ string, parseToolCallString @ string ];

inlineToolCall[ string_String, as_ ] :=
    With[ { formatter = $ChatHandlerData[ "ChatNotebookSettings", "ProcessingFunctions", "FormatToolCall" ] },
        makeInlineToolCallCell[
            formatter[ string, as ],
            as
        ] /; MatchQ[ formatter, Except[ None | _Missing ] ]
    ];

inlineToolCall[ string_String, as_ ] :=
    makeInlineToolCallCell[
        FormatToolCall[ string, as, <| "Status" -> If[ TrueQ @ $dynamicText, "Streaming", "Finished" ] |> ],
        as
    ];

inlineToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInlineToolCallCell*)
makeInlineToolCallCell // beginDefinition;

(* The tool call string and the parameters can be large (e.g. the text of a skill, or the cells to write), so they're not in
   the tagging rules if the template has them, or while they stream, when nothing reads them. Boxes of a custom
   "FormatToolCall" and of cloud notebooks have no other place for them: *)
makeInlineToolCallCell[ expr_, as_Association ] := With[ { boxes = ToBoxes @ expr },
    Cell[
        BoxData @ boxes,
        "InlineToolCall",
        Background   -> None,
        TaggingRules -> KeyDrop[
            as,
            {
                "Icon", "CallIcon", "Result", "FormattingFunction",
                If[ TrueQ @ $dynamicText || MatchQ[ boxes, TemplateBox[ _, $$toolCallTemplate, ___ ] ], Splice @ $toolCallDataKeys, Nothing ]
            }
        ]
    ]
];

makeInlineToolCallCell[ expr_, _Failure ] := Cell[
    BoxData @ ToBoxes @ expr,
    "FailedToolCall",
    Background -> None
];

makeInlineToolCallCell // endDefinition;

$toolCallDataKeys  = { "ToolCall", "Parameters" };
$$toolCallTemplate = "ChatToolCall"|"ChatToolCallPending";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallCellData*)

(* The tagging rules of a tool call cell, with the tool call string and the parameters from its template. Cells of earlier
   versions have these in the tagging rules: *)
toolCallCellData // beginDefinition;

toolCallCellData[ Cell[ boxes_, "InlineToolCall", ___, TaggingRules -> rules_, ___ ] ] :=
    <| rules, FirstCase[ boxes, TemplateBox[ { ___, data_Association }, $$toolCallTemplate, ___ ] :> data, <| |> ] |>;

toolCallCellData[ _Cell ] := <| |>;

toolCallCellData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseToolCallString*)
parseToolCallString // beginDefinition;
parseToolCallString[ string_String ] := parseToolCallString[ parseToolCallID @ string, string ];
parseToolCallString[ id_String, string_String ] := parseFullToolCallString[ id, string ];
parseToolCallString[ _Missing, string_String ] := parsePartialToolCallString @ string;
parseToolCallString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parsePartialToolCallString*)
parsePartialToolCallString // beginDefinition;

(* TODO: define a `parsePartialSimpleToolCallString` that can also be used in `simpleToolRequestParser` *)

parsePartialToolCallString[ string_String ] /; $simpleToolMethod := Enclose[
    Catch @ Module[ { command, argString, tool, name, paramNames, params, label, result },
        command = First @ ConfirmMatch[
            StringCases[
                string,
                StartOfString ~~ $$ws ~~ ("/" ~~ cmd: $$cmd) ~~ $$eol ~~ ___ :> cmd,
                1
            ],
            { _String },
            "Command"
        ];

        If[ ! toolShortNameQ @ command,
            Throw @ Failure[
                "InvalidToolCall",
                <|
                    "MessageTemplate"   -> "No tool found that uses the command \"`1`\".",
                    "MessageParameters" -> { command }
                |>
            ]
        ];

        argString = First[
            StringCases[
                string,
                Shortest @ StringExpression[
                    StartOfString,
                    $$ws,
                    "/",
                    command,
                    WhitespaceCharacter...,
                    "\n",
                    a___,
                    "/exec"|EndOfString
                ] :> a,
                1
            ],
            Missing[ ]
        ];

        tool = ConfirmMatch[ $ChatHandlerData[ "ToolShortNames" ][ command ], _LLMTool, "Tool" ];
        name = ConfirmBy[ toolName @ tool, StringQ, "ToolName" ];

        If[ StringQ @ argString,
            paramNames = Keys @ ConfirmMatch[ tool[ "Parameters" ], KeyValuePattern @ { }, "ParameterNames" ];
            params = ConfirmBy[
                parseSimpleToolCallParameterStrings[ paramNames, argString ],
                AssociationQ,
                "Parameters"
            ]
            ,
            params = <| |>
        ];

        { label, params } = takeToolCallLabel[ tool, params ];

        result = First[ StringCases[ string, "RESULT\n" ~~ r___ ~~ "\nENDRESULT" :> r ], "" ];

        (* A pending tool call shows its input as the finished one will (see parseFullToolCallString): *)
        DeleteMissing @ <|
            "Name"               -> name,
            "DisplayName"        -> getToolDisplayName @ tool,
            "Icon"               -> getToolIcon @ tool,
            "CallIcon"           -> getToolCallIcon @ tool,
            "FormattingFunction" -> If[ TrueQ @ $pendingToolCall, getToolFormattingFunction @ tool, Missing[ ] ],
            "Label"              -> toolCallLabels[
                tool,
                label,
                toolCallArgumentsState[ string, "/exec" ],
                <| "Parameters" -> params, If[ result === "", Nothing, "Result" -> result ] |>
            ],
            "ToolCall"           -> StringTrim @ string,
            "Parameters"         -> params,
            "Result"             -> result
        |>
    ],
    throwInternalFailure
];

parsePartialToolCallString[ string_String ] /; StringMatchQ[ string, "TOOLCALL:"~~__~~"{"~~___ ] :=
    Module[ { noPrefix, noSuffix, name, tool, displayName, icon, callIcon, query, result, state },

        noPrefix    = StringDelete[ string, StartOfString~~"TOOLCALL:" ];
        noSuffix    = StringTrim @ StringDelete[ noPrefix, "ENDRESULT"~~___~~EndOfString ];
        name        = StringTrim @ StringDelete[ noSuffix, ("\n"|"{")~~___~~EndOfString ];
        tool        = getToolByName @ name;
        displayName = getToolDisplayName[ tool, name ];
        icon        = getToolIcon @ tool;
        callIcon    = getToolCallIcon @ tool;
        query       = First[ StringCases[ string, "TOOLCALL:" ~~ q___ ~~ "\nRESULT" :> q ], "" ];
        (* A pending tool call has no result yet (see pendingToolCallItems in SendChat.wl): *)
        If[ query === "" && TrueQ @ $pendingToolCall, query = StringDelete[ noPrefix, "\n"... ~~ EndOfString ] ];
        result      = First[ StringCases[ string, "RESULT\n" ~~ r___ ~~ "\nENDRESULT" :> r ], "" ];

        state       = toolCallArgumentsState[ string, "ENDARGUMENTS" ];

        addToolCallLabel[
            <|
                "Name"        -> name,
                "DisplayName" -> displayName,
                "Icon"        -> icon,
                "CallIcon"    -> callIcon,
                "ToolCall"    -> StringTrim @ string,
                "Parameters"  -> StringTrim @ query,
                "Result"      -> StringTrim @ result
            |>,
            toolCallLabels[
                tool,
                partialToolCallLabel[ noPrefix, state ],
                state,
                (* A finished call has its result, so that a label function can tell it from one in progress: *)
                <| partialToolCallInfo[ tool, noPrefix, state ], If[ StringTrim @ result === "", Nothing, "Result" -> StringTrim @ result ] |>
            ]
        ]
    ];

parsePartialToolCallString[ string_String ] := <| "ToolCall" -> StringTrim @ string |>;

parsePartialToolCallString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*addToolCallLabel*)
(* Tools without labels (see toolCallLabels) show "Using <tool>" and "Used <tool>": *)
addToolCallLabel // beginDefinition;
addToolCallLabel[ as_Association, labels: { _, _ } ] := Append[ as, "Label" -> labels ];
addToolCallLabel[ as_Association, _Missing ] := as;
addToolCallLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallArgumentsState*)
(* Whether the arguments of a partial tool call are still being written. They are complete once the tool is evaluated
   ($pendingToolCall), since the stop token that ends them (e.g. "/exec") is not part of the text: *)
toolCallArgumentsState // beginDefinition;

toolCallArgumentsState[ string_String, end_String ] :=
    If[ TrueQ @ $pendingToolCall || StringContainsQ[ string, end ], "Complete", "Writing" ];

toolCallArgumentsState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseFullToolCallString*)
parseFullToolCallString // beginDefinition;

parseFullToolCallString[ id_String, string_String ] :=
    parseFullToolCallString[ id, $toolEvaluationResults[ id ], string ];

parseFullToolCallString[ id_, _Missing, string_String ] :=
    parsePartialToolCallString @ string;

parseFullToolCallString[ id_, failed_Failure, string_String ] :=
    failed;

parseFullToolCallString[ id_String, resp: HoldPattern[ _LLMToolResponse ], string_String ] :=
    Replace[
        parseFullToolCallString[
            id,
            resp[ "Tool" ],
            resp[ "InterpretedParameterValues" ],
            resp[ "Output" ],
            string
        ],
        as_Association :> addToolCallLabel[ as, finishedToolCallLabels[ id, resp ] ]
    ];

(* The tool couldn't be called (see toolResponseString): *)
parseFullToolCallString[ id_String, _, _Failure|_Missing, failed_Failure, string_ ] :=
    failed;

parseFullToolCallString[ id_String, tool: HoldPattern[ _LLMTool ], parameters_Association, output_, string_ ] :=
    $lastFullParsed = <|
        "ID"                 -> id,
        "Name"               -> toolName @ tool,
        "DisplayName"        -> getToolDisplayName @ tool,
        "Icon"               -> getToolIcon @ tool,
        "CallIcon"           -> getToolCallIcon @ tool,
        "FormattingFunction" -> getToolFormattingFunction @ tool,
        "ToolCall"           -> StringTrim @ string,
        "Parameters"         -> parameters,
        "Result"             -> output,
        "Open"               -> TrueQ @ $openToolCallBoxes
    |>;

parseFullToolCallString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*parseToolCallID*)
parseToolCallID // beginDefinition;

parseToolCallID[ string_String? StringQ ] :=
    Replace[
        StringReplace[
            string,
            {
                StringExpression[
                    StartOfString,
                    WhitespaceCharacter...,
                    Alternatives[
                        "TOOLCALL:",
                        StartOfLine ~~ "/" ~~ cmd: Except[ WhitespaceCharacter ].. ~~ WhitespaceCharacter... ~~ "\n"
                    ],
                    ___,
                    "ENDRESULT(",
                    hex: (LetterCharacter|DigitCharacter)..,
                    ")",
                    WhitespaceCharacter...,
                    EndOfString
                ] :> hex,
                StartOfString ~~ ___ ~~ EndOfString :> ""
            }
        ],
        "" -> Missing[ "NotAvailable" ]
    ];

parseToolCallID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolCallBoxLabel*)
makeToolCallBoxLabel // beginDefinition;

makeToolCallBoxLabel[ as: KeyValuePattern[ "DisplayName" -> name_String ] ] :=
    makeToolCallBoxLabel[ as, name ];

makeToolCallBoxLabel[ as: KeyValuePattern[ "Name" -> name_String ] ] :=
    makeToolCallBoxLabel[
        as,
        StringRiffle @ Capitalize @ StringSplit[
            StringDelete[ StringTrim @ name, (Whitespace|"{") ~~ ___ ~~ EndOfString ],
            "_"
        ]
    ];

makeToolCallBoxLabel[ as_Association ] :=
    If[ toolCallCancelledQ @ as, tr[ "FormattingToolCancelledUnnamed" ], tr[ "FormattingToolUsingLoading" ] ];

(* A streaming tool call can be opened once some of its arguments have arrived (GH#2013): *)
makeToolCallBoxLabel[ as: KeyValuePattern @ { "Result" -> "", "ToolCall" -> _String? toolCallArgumentsQ }, name_String ] /;
    $dynamicText && MatchQ[ $streamingToolCallOpen, Hold[ _Symbol ] ] :=
        streamingToolCallView[ as, name, $streamingToolCallOpen ];

makeToolCallBoxLabel[ as_Association, name_String ] /; $dynamicText :=
    fakeOpenerView @ makeToolCallBoxLabel0[ as, name, toolCallIcon[ as, $fakeOpenerColor ] ];

makeToolCallBoxLabel[ as_Association, name_String ] /; toolCallTemplateQ[ ] :=
    makeToolCallTemplate[ resolveToolFormatter @ as, name ];

makeToolCallBoxLabel[ as0_Association, name_String ] :=
    With[ { as = resolveToolFormatter @ as0 },
        openerView[
            {
                Function[ col, makeToolCallBoxLabel0[ as, name, toolCallIcon[ as, col ] ] ],
                (*TODO: custom interface LLM 667 *)
                TabView[
                    {
                        "Raw"         -> makeToolCallRawView @ as,
                        "Interpreted" -> makeToolCallInterpretedView @ as
                    },
                    2,
                    ImageSize  -> Automatic,
                    LabelStyle -> { FontSize -> 12 }
                ],
                "Tool"
            },
            TrueQ @ as0[ "Open" ]
        ]
    ];

makeToolCallBoxLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallArgumentsQ*)

(* Whether a (trimmed) tool call string has anything after its start, which is "TOOLCALL: name" and "{", or the
   "/command" line with the simple tool method. A service tool call on the responses endpoint is only its start until
   the whole request arrives (see toolCallStartHandler in SendChat.wl). The start is short, so a longer string isn't
   matched, which would take time proportional to its length: *)
toolCallArgumentsQ // beginDefinition;

toolCallArgumentsQ[ toolCall_String ] :=
    StringLength @ toolCall > 200 || ! StringMatchQ[ toolCall, $$toolCallStart ];

toolCallArgumentsQ // endDefinition;

$$toolCallStart = Alternatives[
    "TOOLCALL:" ~~ WhitespaceCharacter... ~~ Except[ WhitespaceCharacter|"{" ].. ~~ WhitespaceCharacter... ~~ ("{"|""),
    "/" ~~ Except[ WhitespaceCharacter ]..
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*streamingToolCallView*)

(* A tool call whose arguments are still streaming, in the streaming display. It's closed by default, and opening it shows
   the end of the tool call string as it streams in. The open state is `open`, a variable of the display's DynamicModule
   (see withStreamingToolCallState in SendChat.wl), so it's kept when the display is refreshed. It's toggled in the front
   end only, and the display, which tracks it, shows the other view. *)
streamingToolCallView // beginDefinition;

streamingToolCallView[ as_Association, name_String, Hold[ open_Symbol ] ] := (
    $streamingToolCallShown = True;
    With[
        {
            label = makeToolCallBoxLabel0[ as, name, toolCallIcon[ as, $fakeOpenerColor ] ]
        },
        (* Only the current view is built: `open` is tracked by the display, which is refreshed when it's toggled: *)
        Style[
            If[ TrueQ @ open,
                Grid[
                    {
                        { streamingOpenerRow[ label, Down, Hold @ open ], SpanFromLeft },
                        {
                            streamingToolCallDivider @ open,
                            streamingToolCallRawView @ streamingToolCallRawText @ Lookup[ as, "ToolCall", "" ]
                        }
                    },
                    (* With baseline alignment, the raw view's baseline (its cell's, inside a pane aligned to the
                       bottom) put an empty band above it in the sidebar and the assistant window: *)
                    Alignment        -> { Left, { Baseline, Top } },
                    BaselinePosition -> { 1, 1 },
                    BaseStyle        -> { ShowStringCharacters -> False },
                    Spacings         -> { 0.6, 0.5 }
                ],
                Grid[
                    { { streamingOpenerRow[ label, Right, Hold @ open ] } },
                    Alignment        -> { Left, Baseline },
                    BaselinePosition -> { 1, 1 },
                    BaseStyle        -> { ShowStringCharacters -> False }
                ]
            ],
            "OpenerView",
            Deployed     -> False,
            StripOnInput -> False
        ]
    ]
);

streamingToolCallView // endDefinition;


(* The opener row has three copies of the label (default, hover and pressed), so making its boxes costs more than the
   rest of the view. The label rarely changes while the arguments stream (e.g. once the model's tool call label is
   complete, see toolCallLabels), so the boxes are cached: *)
streamingOpenerRow // beginDefinition;

streamingOpenerRow[ label_, direction_, Hold[ open_Symbol ] ] :=
    With[ { key = { label, direction, Hold @ open } },
        Lookup[
            $streamingOpenerRowCache,
            Key @ key,
            addToCache[
                $streamingOpenerRowCache,
                $maxStreamingOpenerRowCacheSize,
                key,
                RawBoxes @ ToBoxes @ clickableOpenerRow[ Dynamic @ open, label, direction ]
            ]
        ]
    ];

streamingOpenerRow // endDefinition;

$streamingOpenerRowCache        = <| |>;
$maxStreamingOpenerRowCacheSize = 20;


streamingToolCallDivider // beginDefinition;
streamingToolCallDivider // Attributes = { HoldFirst };

streamingToolCallDivider[ open_Symbol ] := Item[
    MouseAppearance[
        Button[
            "",
            (* Null result: the front end reports non-Null results as an "unknown packet" when Evaluator -> None *)
            FEPrivate`Set[ open, False ]; Null,
            Appearance -> openerViewDividerAppearance[ "Tool" ],
            Evaluator  -> None
        ],
        "LinkHand"
    ],
    ItemMargins -> { { 3.5, 0 }, { 0, 0 } }
];

streamingToolCallDivider // endDefinition;


(* The end of the tool call string, without markdown formatting, in a pane of fixed height that shows its last lines: *)
streamingToolCallRawView // beginDefinition;

streamingToolCallRawView[ raw_String ] := Framed[
    Framed[
        Pane[
            RawBoxes @ Cell[ TextData @ raw, "Text", "RawToolCall", Background -> None, FontSize -> 11 ],
            Alignment       -> { Left, Bottom },
            ImageSize       -> { Scaled[ 1 ], UpTo[ 300 ] },
            ImageSizeAction -> "Clip"
        ],
        Background   -> color @ "Gray100_10",
        BaseStyle    -> "Text",
        FrameMargins -> 5,
        FrameStyle   -> None,
        ImageSize    -> { Scaled[ 1 ], Automatic }
    ],
    Background   -> color @ "Gray100_10",
    FrameMargins -> 10,
    FrameStyle   -> None
];

streamingToolCallRawView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*streamingToolCallRawText*)

(* The last lines of a tool call string. Escapes in JSON arguments are decoded so that strings (e.g. the markdown of a
   notebook) are readable, which is only for display (\uXXXX escapes are left as they are). Only the end of the string is
   used, so the work doesn't grow with the length of the tool call: *)
streamingToolCallRawText // beginDefinition;

streamingToolCallRawText[ string_String ] := Module[ { text },
    text = StringTake[ string, -Min[ StringLength @ string, $streamingToolCallRawCharacters ] ];
    If[ ! TrueQ @ $simpleToolMethod,
        text = StringReplace[ text, { "\\n" -> "\n", "\\t" -> "\t", "\\\"" -> "\"", "\\\\" -> "\\" } ]
    ];
    With[ { lines = StringSplit[ text, "\n", All ] },
        StringRiffle[ Take[ lines, -Min[ Length @ lines, $streamingToolCallRawLines ] ], "\n" ]
    ]
];

streamingToolCallRawText // endDefinition;

(* About as many lines as fit in the pane of streamingToolCallRawView (wrapped long lines are clipped at the top): *)
$streamingToolCallRawCharacters = 5000;
$streamingToolCallRawLines      = 20;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolCallTemplate*)

(* A finished or pending tool call is a "ChatToolCall" or "ChatToolCallPending" template (see Styles.wl), which only has
   the data. The cell's tagging rules give the rest: "Open" (the open state) and "Label". The cloud uses the openers below,
   and the streaming display uses fakeOpenerView. *)
toolCallTemplateQ // beginDefinition;
toolCallTemplateQ[ ] := ! TrueQ @ $cloudNotebooks && ! TrueQ @ $CloudEvaluation;
toolCallTemplateQ // endDefinition;


makeToolCallTemplate // beginDefinition;

(* A pending tool call has the input, so it can be opened while the tool is evaluated: *)
makeToolCallTemplate[ as: KeyValuePattern[ "Result" -> "" ], name_String ] /; TrueQ @ $pendingToolCall :=
    RawBoxes @ TemplateBox[
        { toolCallIconName @ as, name, toolCallInputBoxes @ as, toolCallTemplateData @ as },
        "ChatToolCallPending"
    ];

makeToolCallTemplate[ as_Association, name_String ] :=
    Module[ { input, output },
        input  = toolCallInputBoxes @ as;
        output = toolCallBoxes @ makeToolCallResultBoxes @ as;
        (* Very large content is only sent to the front end when the tool call is opened: *)
        If[ ByteCount @ { input, output } > 50000,
            { input, output } = toolCallBoxes @* compressUntilViewed /@ RawBoxes /@ { input, output }
        ];
        RawBoxes @ TemplateBox[
            {
                toolCallIconName @ as,
                name,
                input,
                output,
                If[ MatchQ[ as, KeyValuePattern[ "Result" -> "" ] ] && toolCallCancelledQ @ as, "Cancelled", "Finished" ],
                toolCallTemplateData @ as
            },
            "ChatToolCall"
        ]
    ];

makeToolCallTemplate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallTemplateData*)
(* What the Raw tab shows, and what toolCallCellData gives. The front end would read "\r\n" (e.g. in the code of an
   evaluator call) as two line breaks: *)
toolCallTemplateData // beginDefinition;
toolCallTemplateData[ as_Association ] :=
    KeyTake[ as, $toolCallDataKeys ] /. s_String :> RuleCondition @ StringReplace[ s, "\r\n" -> "\n" ];
toolCallTemplateData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallInputBoxes*)
toolCallInputBoxes // beginDefinition;
toolCallInputBoxes[ as_Association ] := toolCallBoxes @ makeToolCallInputSection @ as;
toolCallInputBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallBoxes*)
(* The boxes of a section, without the InterpretationBox that ToBoxes gives cells: *)
toolCallBoxes // beginDefinition;
toolCallBoxes[ expr_ ] := Replace[ ToBoxes @ expr /. $synchronousBoxRule, InterpretationBox[ boxes_, ___ ] :> boxes ];
toolCallBoxes // endDefinition;

(* Templates of the front end (in Core.nb) that have the images described below. These are the starts of their names: *)
$synchronousTemplates = Alternatives[
    "CenteredInterval",
    "EntityClass",
    "EntityPropertyClass",
    "FiniteFieldElement",
    "ImplicitEntity",         (* also an EntityProperty with qualifiers *)
    "LightDarkSwitched",
    "NotebookObject",
    "NumericalApproximation", (* Root and AlgebraicNumber *)
    "SystemColor",
    "ThemeColor"
];

(* The templates update their content asynchronously (see toolCallContent in Styles.wl), but then the front end shows a
   red box in place of an image that depends on a CurrentValue (e.g. for light and dark mode) or is read from a file,
   such as the "+" of a summary box or an icon (IconizedObject). These images don't need the main kernel, so they're
   made synchronous again. If the images are in one of the front end's own templates, the whole template or icon is
   wrapped. This doesn't find images that are only made when they're shown, as in a Manipulate (GH#2189): *)
$synchronousBoxRule = box: Alternatives[
    DynamicBox[ FEPrivate`FrontEndResource[ __ ], ___ ],
    InterpretationBox[ DynamicModuleBox[ _, TemplateBox[ _, "IconizedObject", ___ ], ___ ], __ ],
    TemplateBox[ _, _String? (StringStartsQ @ $synchronousTemplates), ___ ]
] :> StyleBox[ box, DynamicBoxOptions -> { SynchronousUpdating -> True } ];

(* Code that leaves the tool call (see getCodeBlockContent) gets its original boxes back: *)
$removeSynchronousBoxRule = StyleBox[ box_, DynamicBoxOptions -> { SynchronousUpdating -> True } ] :> box;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallIconName*)
(* The template looks up the "ToolIconCall<name>" resource in the front end, so it only gets names of resources that
   exist. Custom "CallIcon" functions can't run in the front end, so they get the generic icon for now. *)
$toolCallIconNames = {
    "CreateNotebook",
    "DocumentationLookup",
    "DocumentationSearcher",
    "FileReader",
    "GenericTool",
    "RepositoryTool",
    "WebFetcher",
    "WebImageSearcher",
    "WebSearcher",
    "WolframAlpha",
    "WolframLanguageEvaluator"
};

toolCallIconName // beginDefinition;

(* Built-in glyphs (toolCallIconResource in Tools/Common.wl) give a "ToolIconCall<name>" resource for any color: *)
toolCallIconName[ KeyValuePattern[ "CallIcon" -> icon_Function ] ] :=
    Replace[
        Quiet @ icon @ None,
        {
            Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "ChatbookExpressions", resource_String ][ None ] ], ___ ] :>
                With[ { name = StringDelete[ resource, StartOfString ~~ "ToolIconCall" ] },
                    If[ MemberQ[ $toolCallIconNames, name ], name, "GenericTool" ]
                ],
            _ -> "GenericTool"
        }
    ];

toolCallIconName[ _ ] := "GenericTool";

toolCallIconName // endDefinition;


makeToolCallBoxLabel0 // beginDefinition;

(* The labels are templates such as "Used `1`", so each language can put the tool name where it reads best. Saved chats
   from earlier versions use the "FormattingToolUsed" and "FormattingToolUsing" prefixes instead, so those resources
   need to stay. *)
makeToolCallBoxLabel0[ as: KeyValuePattern[ "Result" -> "" ], string_String, icon_ ] /; toolCallCancelledQ @ as := {
    toolCallIconPane @ icon,
    trTemplate[ "FormattingToolCancelledTemplate", Style[ string, FontWeight -> "Plain" ] ]
};

makeToolCallBoxLabel0[ as: KeyValuePattern[ "Result" -> "" ], string_String, icon_ ] /; TrueQ @ $pendingToolCall := {
    toolCallIconPane @ icon,
    toolCallHeaderText[ as, string, "FormattingToolUsingTemplate" ],
    activeToolProgressIndicator[ ]
};

makeToolCallBoxLabel0[ as: KeyValuePattern[ "Result" -> "" ], string_String, icon_ ] /; TrueQ @ $dynamicText := {
    toolCallIconPane @ icon,
    Style[ toolCallHeaderText[ as, string, "FormattingToolUsingTemplate" ], FontColor -> $fakeOpenerColor ],
    activeToolProgressIndicator[ ]
};

makeToolCallBoxLabel0[ as_, string_String, icon_ ] := {
    toolCallIconPane @ icon,
    toolCallHeaderText[ as, string, "FormattingToolUsedTemplate" ]
};

makeToolCallBoxLabel0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallHeaderText*)
(* The tool call's label (see toolCallLabels), in the form for its state, or the "Using `1`" or "Used `1`" template with
   the tool name. The "ChatToolCall" templates show the label from the cell's tagging rules the same way (see
   toolCallLabel in Styles.wl). *)
toolCallHeaderText // beginDefinition;

toolCallHeaderText[ KeyValuePattern[ "Label" -> { active_, done_ } ], _, template_String ] :=
    Style[
        Replace[
            If[ template === "FormattingToolUsedTemplate", done, active ],
            resource: FEPrivate`FrontEndResource[ __ ] :> Dynamic @ resource
        ],
        FontWeight -> "Plain"
    ];

toolCallHeaderText[ _, string_String, template_String ] :=
    trTemplate[ template, Style[ string, FontWeight -> "Plain" ] ];

toolCallHeaderText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallCancelledQ*)

(* A tool call is no longer in progress once the output is finished, so without "ENDRESULT" it was never completed (e.g.
   the chat was stopped). A tool call that's written before its result is available is still in progress (see
   writePendingToolCallInPlace in SendChat.wl). *)
toolCallCancelledQ // beginDefinition;
toolCallCancelledQ[ as_Association ] := And[
    ! TrueQ @ $dynamicText,
    ! TrueQ @ $pendingToolCall,
    StringFreeQ[ Lookup[ as, "ToolCall", "" ], "ENDRESULT" ]
];
toolCallCancelledQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallIcon*)
$fakeOpenerColor = RGBColor[ 0.53214525, 0.6238195470000001, 0.67275 ];

toolCallIcon // beginDefinition;
toolCallIcon[ KeyValuePattern[ "CallIcon" -> icon_Function ], color_ ] := icon @ color;
toolCallIcon[ _, color_ ] := getToolCallIcon[ None ][ color ];
toolCallIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*activeToolProgressIndicator*)
activeToolProgressIndicator // beginDefinition;

activeToolProgressIndicator[ ] :=
    RawBoxes @ TagBox[ ToBoxes @ chatbookIcon[ "PercolateProgressAnimation", False ], "ChatbookActiveToolProgress" ];

activeToolProgressIndicator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallIconPane*)
toolCallIconPane // beginDefinition;

toolCallIconPane[ icon_ ] := Pane[
    icon,
    Alignment        -> { Left, Center },
    BaselinePosition -> Scaled[ 0.27 ],
    ContentPadding   -> False,
    FrameMargins     -> { { 0, 0 }, { 0, 0 } },
    ImageMargins     -> { { 0, 2}, { 2, 2 } },
    ImageSize        -> { 20, 20 },
    ImageSizeAction  -> "ShrinkToFit"
];

toolCallIconPane // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeToolCallRawView*)
makeToolCallRawView // beginDefinition;

makeToolCallRawView[ KeyValuePattern[ "ToolCall" -> raw_String ] ] :=
    Framed[
        Framed[
            RawBoxes @ Cell[
                BoxData @ ToBoxes @ wideScrollPane @ raw,
                "Text", "RawToolCall",
                FontSize   -> 11,
                Background -> None
            ],
            Background   -> color @ "Gray100_10",
            FrameMargins -> 5,
            FrameStyle   -> None,
            ImageSize    -> { Scaled[ 1 ], Automatic },
            BaseStyle    -> "Text"
        ],
        Background   -> color @ "Gray100_10",
        FrameStyle   -> None,
        FrameMargins -> 10
    ];

makeToolCallRawView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeToolCallInterpretedView*)
makeToolCallInterpretedView // beginDefinition;

makeToolCallInterpretedView[ as_Association ] :=
    Framed[
        Column[
            {
                Item[
                    Pane[ Style[ (*FIXME:TR*)"INPUT", FontSize -> 11 ], FrameMargins -> { { 5, 5 }, { 1, 1 } } ],
                    ItemSize   -> Fit,
                    Background -> color @ "Gray95_15"
                ],
                Framed[
                    makeToolCallInputSection @ as,
                    Background   -> color @ "Gray100_10",
                    FrameMargins -> 5,
                    FrameStyle   -> None,
                    ImageSize    -> { Scaled[ 1 ], Automatic }
                ],
                Item[
                    Pane[ Style[ (*FIXME:TR*)"OUTPUT", FontSize -> 11 ], FrameMargins -> { { 5, 5 }, { 1, 1 } } ],
                    ItemSize   -> Fit,
                    Background -> color @ "Gray95_15"
                ],
                Framed[
                    makeToolCallOutputSection @ as,
                    Background   -> color @ "Gray100_10",
                    FrameMargins -> 5,
                    FrameStyle   -> None,
                    ImageSize    -> { Scaled[ 1 ], Automatic }
                ]
            },
            Alignment -> Left
        ],
        Background   -> color @ "Gray100_10",
        BaseStyle    -> { Editable -> False },
        FrameStyle   -> None,
        FrameMargins -> 10
    ];

makeToolCallInterpretedView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolCallInputSection*)
makeToolCallInputSection // beginDefinition;

makeToolCallInputSection[ as: KeyValuePattern[ "Parameters" -> params_Association ] ] := Enclose[
    Module[ { formatter },
        formatter = Confirm[ as[ "FormattingFunction" ], "FormattingFunction" ];
        Grid[
            KeyValueMap[ { #1, formatter[ #2, "Parameters", #1 ] } &, params ],
            Alignment  -> Left,
            BaseStyle  -> { "Text", LineBreakWithin -> Automatic },
            Dividers   -> All,
            FrameStyle -> color @ "Gray90_35",
            Spacings   -> 1
        ]
    ],
    throwInternalFailure[ makeToolCallInputSection @ as, ## ] &
];

makeToolCallInputSection[ KeyValuePattern[ "Parameters" -> query_String ] ] :=
    TextCell[ query, "Program", FontSize -> 0.75 * Inherited, Background -> None ];

makeToolCallInputSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resolveToolFormatter*)
resolveToolFormatter // beginDefinition;
resolveToolFormatter[ as_Association ] := <|
    as,
    escapeLinearSyntax @ KeyTake[ as, $toolCallDataKeys ], (* what the model wrote *)
    "FormattingFunction" -> resolveToolFormatter0 @ as
|>;
resolveToolFormatter // endDefinition;

resolveToolFormatter0 // beginDefinition;
resolveToolFormatter0[ as_Association ] := resolveToolFormatter0 @ Lookup[ as, "FormattingFunction", textToolFormatter @ as ];
resolveToolFormatter0[ Automatic      ] := clickToCopy @ If[ StringQ @ #1, escapeLinearSyntax @ #1, #1 ] &;
resolveToolFormatter0[ Inherited      ] := toolAutoFormatter;
resolveToolFormatter0[ None           ] := #1 &;
resolveToolFormatter0[ f_             ] := f;
resolveToolFormatter0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*textToolFormatter*)
(* A tool call that's only known as text (e.g. in a chat from an earlier session) has the string that the model got as
   its result, which is formatted as markdown, unless the tool shows its results as plain text: *)
textToolFormatter // beginDefinition;

textToolFormatter[ as_Association ] :=
    Replace[ getToolFormattingFunction @ getToolByName @ Lookup[ as, "Name", "" ], Except[ toolPlainTextFormatter ] -> Inherited ];

textToolFormatter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolAutoFormatter*)
toolAutoFormatter // beginDefinition;

toolAutoFormatter[ KeyValuePattern[ "Result" -> result_ ], "Result" ] :=
    toolAutoFormatter[ result, "Result" ];

toolAutoFormatter[ result_String, "Result" ] := RawBoxes @ Cell[
    TextData @ Block[ { $autoCorrectWLCode = False }, reformatTextData @ result ],
    "Text",
    Background -> None
];

toolAutoFormatter[ parameter_, "Parameters", ___ ] := clickToCopy @ parameter;

toolAutoFormatter[ result_, ___ ] := result;

toolAutoFormatter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolPlainTextFormatter*)
(* For tools that give text from web pages or files. That isn't markdown (e.g. "# of items" isn't a heading), so it's
   shown as it is. Other results (e.g. the table of web search results) are formatted as usual: *)
toolPlainTextFormatter // beginDefinition;

toolPlainTextFormatter[ KeyValuePattern[ "Result" -> result_ ], "Result" ] :=
    toolPlainTextFormatter[ result, "Result" ];

toolPlainTextFormatter[ result_String, "Result" ] :=
    RawBoxes @ Cell[ TextData @ { escapeLinearSyntax @ result }, "Text", Background -> None ];

toolPlainTextFormatter[ result_, "Result" ] := toolAutoFormatter[ escapeLinearSyntax @ result, "Result" ];

toolPlainTextFormatter[ args___ ] := toolAutoFormatter @ args;

toolPlainTextFormatter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*clickToCopy*)
(* Shows an expression that is copied when it's clicked. Unlike the built-in ClickToCopy, this shows and copies strings
   without quotes, and doesn't center the expression: *)
clickToCopy // beginDefinition;

clickToCopy[ expr_ ] := EventHandler[
    fancyTooltip[
        MouseAppearance[
            Mouseover[ clickToCopyLabel[ expr, None ], clickToCopyLabel[ expr, color @ "Blue_E0F2FC_344858" ] ],
            "LinkHand"
        ],
        tr[ "FormattingCopyToClipboardTooltip" ]
    ],
    { "MouseClicked" :> (CopyToClipboard @ expr; Quiet @ Needs[ "Wolfram`Chatbook`" -> None ]; attachCopiedTooltip[ ]) }
];

clickToCopy // endDefinition;


clickToCopyLabel // beginDefinition;
clickToCopyLabel[ expr_, bg_ ] := Framed[ expr, Background -> bg, FrameMargins -> 1, FrameStyle -> None, RoundingRadius -> 2 ];
clickToCopyLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolCallOutputSection*)
makeToolCallOutputSection // beginDefinition;

makeToolCallOutputSection[ KeyValuePattern[ "Result" -> "" ] ] /; TrueQ @ $pendingToolCall :=
    activeToolProgressIndicator[ ];

makeToolCallOutputSection[ as_Association ] :=
    TextCell[
        wideScrollPane @ makeToolCallResultBoxes @ as,
        "Text",
        Background      -> None,
        FrameBoxOptions -> { BaselinePosition -> Automatic },
        LineBreakWithin -> Automatic,
        PaneBoxOptions  -> { BaselinePosition -> Automatic }
    ];

makeToolCallOutputSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeToolCallResultBoxes*)
(* The formatted result (the "ChatToolCall" template puts it in the same cell and scroll pane as makeToolCallOutputSection): *)
makeToolCallResultBoxes // beginDefinition;

makeToolCallResultBoxes[ as: KeyValuePattern[ "Result" -> result_ ] ] := Enclose[
    Module[ { formatter },
        formatter = Confirm[ as[ "FormattingFunction" ], "FormattingFunction" ];
        ReplaceAll[ formatter[ result, "Result" ], Cell[ bd_BoxData, a___, "Input", b___ ] :> Cell[ bd, a, "Output", b ] ]
    ],
    throwInternalFailure
];

(* A tool call without a result (e.g. a parsed one without "RESULT"): *)
makeToolCallResultBoxes[ _Association ] := "";

makeToolCallResultBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*wideScrollPane*)
wideScrollPane // beginDefinition;

(* This definition is similar to WorkspaceStyles.wl: "ChatCodeBlockTemplate" but has a wider minimum because it has more room initially *)
wideScrollPane[ expr_ ] := Pane[
    Pane[ expr, ImageSize -> Dynamic[ Function[ If[ # > 600, #, 600 ] ][ 0.9*AbsoluteCurrentValue[ { WindowSize, 1 } ] ] ] ],
    ImageSize          -> { Scaled[ 1 ], UpTo[ 400 ] },
    Scrollbars         -> Automatic,
    AppearanceElements -> None
];

wideScrollPane // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
