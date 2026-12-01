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
            string,
            as
        ] /; MatchQ[ formatter, Except[ None | _Missing ] ]
    ];

inlineToolCall[ string_String, as_ ] :=
    makeInlineToolCallCell[
        FormatToolCall[ string, as, <| "Status" -> If[ TrueQ @ $dynamicText, "Streaming", "Finished" ] |> ],
        string,
        as
    ];

inlineToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInlineToolCallCell*)
makeInlineToolCallCell // beginDefinition;

makeInlineToolCallCell[ expr_, string_, as_Association ] := Cell[
    BoxData @ ToBoxes @ expr,
    "InlineToolCall",
    Background   -> None,
    TaggingRules -> KeyDrop[ as, { "Icon", "CallIcon", "Result", "FormattingFunction" } ]
];

makeInlineToolCallCell[ expr_, string_String, failed_Failure ] := Cell[
    BoxData @ ToBoxes @ expr,
    "FailedToolCall",
    Background   -> None,
    TaggingRules -> <| "ToolCall" -> string |>
];

makeInlineToolCallCell // endDefinition;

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
    Catch @ Module[ { command, argString, tool, name, paramNames, params, result },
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

        result = First[ StringCases[ string, "RESULT\n" ~~ r___ ~~ "\nENDRESULT" :> r ], "" ];

        (* A pending tool call shows its input as the finished one will (see parseFullToolCallString), which also
           avoids loading the default formatter (ClickToCopy) while the tool is evaluated: *)
        DeleteMissing @ <|
            "Name"               -> name,
            "DisplayName"        -> getToolDisplayName @ tool,
            "Icon"               -> getToolIcon @ tool,
            "CallIcon"           -> getToolCallIcon @ tool,
            "FormattingFunction" -> If[ TrueQ @ $pendingToolCall, getToolFormattingFunction @ tool, Missing[ ] ],
            "ToolCall"           -> StringTrim @ string,
            "Parameters"         -> params,
            "Result"             -> result
        |>
    ],
    throwInternalFailure
];

parsePartialToolCallString[ string_String ] /; StringMatchQ[ string, "TOOLCALL:"~~__~~"{"~~___ ] :=
    Module[ { noPrefix, noSuffix, name, tool, displayName, icon, callIcon, query, result },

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

        <|
            "Name"        -> name,
            "DisplayName" -> displayName,
            "Icon"        -> icon,
            "CallIcon"    -> callIcon,
            "ToolCall"    -> StringTrim @ string,
            "Parameters"  -> StringTrim @ query,
            "Result"      -> StringTrim @ result
        |>
    ];

parsePartialToolCallString[ string_String ] := <| "ToolCall" -> StringTrim @ string |>;

parsePartialToolCallString // endDefinition;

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
    parseFullToolCallString[
        id,
        resp[ "Tool" ],
        resp[ "InterpretedParameterValues" ],
        resp[ "Output" ],
        string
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
(*makeToolCallTemplate*)

(* A finished or pending tool call is a "ChatToolCall" or "ChatToolCallPending" template (see Styles.wl), which only has
   the data. The cell's tagging rules give the rest: "Open" (the open state) and "ToolCall" (the Raw tab). The cloud
   uses the openers below, and the streaming display uses fakeOpenerView. *)
toolCallTemplateQ // beginDefinition;
toolCallTemplateQ[ ] := ! TrueQ @ $cloudNotebooks && ! TrueQ @ $CloudEvaluation;
toolCallTemplateQ // endDefinition;


makeToolCallTemplate // beginDefinition;

(* A pending tool call has the input, so it can be opened while the tool is evaluated: *)
makeToolCallTemplate[ as: KeyValuePattern[ "Result" -> "" ], name_String ] /; TrueQ @ $pendingToolCall :=
    RawBoxes @ TemplateBox[ { toolCallIconName @ as, name, toolCallInputBoxes @ as }, "ChatToolCallPending" ];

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
                If[ MatchQ[ as, KeyValuePattern[ "Result" -> "" ] ] && toolCallCancelledQ @ as, "Cancelled", "Finished" ]
            },
            "ChatToolCall"
        ]
    ];

makeToolCallTemplate // endDefinition;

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
toolCallBoxes[ expr_ ] := Replace[ ToBoxes @ expr, InterpretationBox[ boxes_, ___ ] :> boxes ];
toolCallBoxes // endDefinition;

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

makeToolCallBoxLabel0[ KeyValuePattern[ "Result" -> "" ], string_String, icon_ ] /; TrueQ @ $pendingToolCall := {
    toolCallIconPane @ icon,
    trTemplate[ "FormattingToolUsingTemplate", Style[ string, FontWeight -> "Plain" ] ],
    activeToolProgressIndicator[ ]
};

makeToolCallBoxLabel0[ KeyValuePattern[ "Result" -> "" ], string_String, icon_ ] /; TrueQ @ $dynamicText := {
    toolCallIconPane @ icon,
    Style[ trTemplate[ "FormattingToolUsingTemplate", Style[ string, FontWeight -> "Plain" ] ], FontColor -> $fakeOpenerColor ],
    activeToolProgressIndicator[ ]
};

makeToolCallBoxLabel0[ as_, string_String, icon_ ] := {
    toolCallIconPane @ icon,
    trTemplate[ "FormattingToolUsedTemplate", Style[ string, FontWeight -> "Plain" ] ]
};

makeToolCallBoxLabel0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolCallCancelledQ*)

(* A tool call is no longer in progress once the output is finished, so without "ENDRESULT" it was never completed (e.g.
   the chat was stopped). A code block or image inside a tool call that's still being written can also put its start in
   a static part of the response (see `$dynamicSplitRules`), which has this label until the response is finished. A tool
   call that's written before its result is available is still in progress (see writePendingToolCallInPlace in
   SendChat.wl). *)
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
resolveToolFormatter[ as_Association ] := Append[ as, "FormattingFunction" -> resolveToolFormatter0 @ as ];
resolveToolFormatter // endDefinition;

resolveToolFormatter0 // beginDefinition;
resolveToolFormatter0[ as_Association ] := resolveToolFormatter0 @ Lookup[ as, "FormattingFunction", Inherited ];
resolveToolFormatter0[ Automatic      ] := clickToCopy[ #1 ] &;
resolveToolFormatter0[ Inherited      ] := toolAutoFormatter;
resolveToolFormatter0[ None           ] := #1 &;
resolveToolFormatter0[ f_             ] := f;
resolveToolFormatter0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolAutoFormatter*)
toolAutoFormatter // beginDefinition;

toolAutoFormatter[ KeyValuePattern[ "Result" -> result_ ], "Result" ] :=
    toolAutoFormatter[ result, "Result" ];

toolAutoFormatter[ result_String, "Result" ] := RawBoxes @ Cell[
    TextData @ reformatTextData @ result,
    "Text",
    Background -> None
];

toolAutoFormatter[ parameter_, "Parameters", ___ ] := clickToCopy @ parameter;

toolAutoFormatter[ result_, ___ ] := result;

toolAutoFormatter // endDefinition;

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
