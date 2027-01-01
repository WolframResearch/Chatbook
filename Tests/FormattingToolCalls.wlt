(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName @ $TestFileName, "Common.wl" } ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "GetDefinitions"
]

VerificationTest[
    Needs[ "Wolfram`Chatbook`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadContext"
]

(* Formatting reads $ChatHandlerData (e.g. for the tool method and the short names of tools). Chats leave it set
   globally on purpose, so it can be left over from other test files that ran in the same kernel: *)
VerificationTest[
    Wolfram`Chatbook`$ChatHandlerData = <| |>,
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "ResetChatHandlerData"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Inputs, tools and helpers used by the tests below.

   Notes for these tests:
   - While streaming, formatted parts are cached by their source text (and not by $ChatHandlerData), so every streaming
     test uses a tool call string that no other test uses (unique ENDRESULT IDs).
   - The default tool formatter shows parameters with clickToCopy, which has its own test. Other tests that display tool
     parameters with it replace it with a stand-in that is easy to match.
*)
VerificationTest[
    (* A finished tool call, as it appears in a response after Chatbook has evaluated the tool and appended the
       result. The text between "TOOLCALL:" and "RESULT" is what the LLM wrote: *)
    tcWebFetcher[ id_String ] := StringJoin[
        "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\n",
        "RESULT\nok\nENDRESULT(", id, ")"
    ];

    (* The "Parameters" of a web_fetcher tool call that's only parsed from its text: *)
    $tcWebFetcherQuery = "web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL";

    (* The TextData items of formatted output, with invisible string differences removed and cells replaced by their
       style names: *)
    tcStyles[ md_String ] := tcStyles[ md, "Finished" ];
    tcStyles[ md_String, status_String ] :=
        Replace[ NormalizeTextData @ FormatMarkdown[ md, status ], Cell[ _, style_String, ___ ] :> style, { 1 } ];

    (* All tool call and discarded material cells in formatted output: *)
    tcCells[ md_String ] := tcCells[ md, "Finished" ];
    tcCells[ md_String, status_String ] :=
        Cases[ FormatMarkdown[ md, status ], Cell[ _, "InlineToolCall"|"FailedToolCall"|"DiscardedMaterial", ___ ], Infinity ];

    (* The tagging rules of the first tool call cell and the data in its template (with sorted keys). CellToString reads
       "ToolCall" from these: *)
    tcTags[ md_String ] := tcTags[ md, "Finished" ];
    tcTags[ md_String, status_String ] := FirstCase[
        FormatMarkdown[ md, status ],
        cell: Cell[ _, "InlineToolCall", ___ ] :> KeySort @ Wolfram`Chatbook`Common`toolCallCellData @ cell,
        Missing[ "NoToolCall" ],
        Infinity
    ];

    (* Summarizes what a closed tool call shows:
       - "State": the initial open state (True/False) of a finished tool call ("ChatToolCall" template, which reads it
         from the "Open" tagging rule) or of a cloud opener, "Static" for the placeholder that only looks like a closed
         opener (streaming output), or "Loading" for the plain "Using tool..." label that's shown when the tool call
         can't be parsed
       - "Label": the "Used"/"Using"/"Cancelled" template resource, without its "Template" suffix, or the tool call
         label that is shown instead: the text resource of a default label (e.g. "FormattingToolLabelDoneWebFetcher")
         or the label that the model wrote
       - "Name": the displayed tool name (None when a label is shown)
       - "Icon": the tool icon resource
       - "Progress": whether the active tool progress indicator is shown *)
    tcLabel[ cell: Cell[ BoxData[ boxes_ ], ___ ] ] := tcLabel[ boxes, tcOpenTag @ cell, tcLabelTag @ cell ];
    tcLabel[ boxes_ ] := tcLabel[ boxes, False, None ];

    (* The templates show the label from the cell's tagging rules (its finished form, or its form in progress), except
       for a cancelled tool call: *)
    tcLabel[ TemplateBox[ { icon_String, name_String, _, _, state: "Finished"|"Cancelled", _ }, "ChatToolCall", ___ ], open_, label_ ] := <|
        "State"    -> open,
        "Label"    -> Which[
            state === "Cancelled"  , "FormattingToolCancelled",
            MatchQ[ label, { _, _ } ], tcLabelText @ Last @ label,
            True                   , "FormattingToolUsed"
        ],
        "Name"     -> If[ state === "Finished" && MatchQ[ label, { _, _ } ], None, name ],
        "Icon"     -> "ToolIconCall" <> icon,
        "Progress" -> False
    |>;

    tcLabel[ TemplateBox[ { icon_String, name_String, _, _ }, "ChatToolCallPending", ___ ], _, label_ ] := <|
        "State"    -> "Pending",
        "Label"    -> If[ MatchQ[ label, { _, _ } ], tcLabelText @ First @ label, "FormattingToolUsing" ],
        "Name"     -> If[ MatchQ[ label, { _, _ } ], None, name ],
        "Icon"     -> "ToolIconCall" <> icon,
        "Progress" -> True
    |>;

    tcLabel[ boxes_, _, _ ] := Module[ { row },
        row = FirstCase[ boxes, GridBox[ { { _GraphicsBox, rest___ } }, ___ ] :> { rest }, { }, Infinity ];
        <|
            "State"    -> tcOpenerState @ boxes,
            "Label"    -> tcRowLabel @ row,
            "Name"     -> FirstCase[ row, Style[ s_String, FontWeight -> "Plain" ] :> s, None, Infinity ],
            "Icon"     -> FirstCase[ row, FEPrivate`FrontEndResource[ "ChatbookExpressions", s_String ][ _ ] :> s, None, Infinity ],
            "Progress" -> ! FreeQ[ row, TagBox[ _, "ChatbookActiveToolProgress" ] ]
        |>
    ];

    (* The template's open state is the "Open" tagging rule of the cell: *)
    tcOpenTag[ Cell[ ___, TaggingRules -> tags_, ___ ] ] := TrueQ @ Lookup[ tags, "Open", False ];
    tcOpenTag[ _ ] := False;

    (* The label's forms { in progress, finished } are the "Label" tagging rule of the cell: *)
    tcLabelTag[ Cell[ ___, TaggingRules -> tags_, ___ ] ] := Lookup[ tags, "Label", None ];
    tcLabelTag[ _ ] := None;

    tcLabelText[ Dynamic[ resource_, ___ ] ] := tcLabelText @ resource;
    tcLabelText[ FEPrivate`FrontEndResource[ "ChatbookStrings", s_String ] ] := s;
    tcLabelText[ s_String ] := s;

    (* A header drawn in the kernel has a "Used `1`" style template, or a label (a text resource, or a string): *)
    tcRowLabel[ row_ ] := FirstCase[
        row,
        HoldPattern @ FrontEndResource[ "ChatbookStrings", s_String ] :> StringDelete[ s, "Template" ~~ EndOfString ],
        FirstCase[
            row,
            DynamicBox[ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", s_String ], _ ], ___ ] :> s,
            FirstCase[ row, StyleBox[ s_String, FontWeight -> "Plain", ___ ] :> ToExpression @ s, None, Infinity ],
            Infinity
        ],
        Infinity
    ];

    (* The "Label" tagging rules of the default labels of these tools: *)
    tcDefaultLabels[ name_String ] := tcDefaultLabels[ name, "FormattingToolLabelActive" <> name ];
    tcDefaultLabels[ name_String, active_String ] := With[ { done = "FormattingToolLabelDone" <> name }, {
        FEPrivate`FrontEndResource[ "ChatbookStrings", active ],
        FEPrivate`FrontEndResource[ "ChatbookStrings", done ]
    } ];

    (* The opener's DynamicModule variable holds its open state (its name is incidental): *)
    tcOpenerState[ DynamicModuleBox[ { Verbatim[ Set ][ _, state: True|False ] }, ___ ] ] := state;
    tcOpenerState[ TagBox[ _, Deploy, ___ ] ] := "Static";
    tcOpenerState[ DynamicBox[ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingToolUsingLoading" ], _ ], ___ ] ] := "Loading";
    tcOpenerState[ other_ ] := Head @ other;

    (* The input and output boxes of a finished tool call, which the "ChatToolCall" template shows in the "Interpreted"
       tab. The "Raw" tab shows the tool call string in the last argument. *)
    tcTemplateArgs[ Cell[ BoxData[ boxes_ ], ___ ] ] := tcTemplateArgs @ boxes;
    tcTemplateArgs[ TemplateBox[ args_List, "ChatToolCall", ___ ] ] := args;
    tcTemplateArgs[ _ ] := Missing[ "NoTemplate" ];

    (* The contents of the INPUT and OUTPUT sections of the "Interpreted" tab: *)
    tcInterpretedView[ boxes_ ] := Replace[
        tcTemplateArgs @ boxes,
        { _, _, input_, output_, _, _ } :> <| "Input" -> tcSection @ input, "Output" -> tcSection @ output |>
    ];

    (* Parameter grids give their rows, the output section gives the formatted result (with invisible string
       differences in formatted markdown removed): *)
    tcSection[ TagBox[ GridBox[ rows_, ___ ], "Grid" ] ] := rows;
    tcSection[ cell_Cell ] := tcNormalizeCell @ cell;
    tcSection[ other_ ] := other;

    tcNormalizeCell[ Cell[ TextData[ items_ ], rest___ ] ] := Cell[ TextData @ NormalizeTextData @ Flatten @ { items }, rest ];
    tcNormalizeCell[ other_ ] := other;

    (* The content of an opener that is compressed until it's viewed (discarded material, or very large content).
       The text of each discarded row is normalized like tcStyles: *)
    tcDiscardedContent[ boxes_ ] := Replace[
        FirstCase[
            boxes,
            HoldPattern @ BaseDecode[ b64_String ] :> BinaryDeserialize @ BaseDecode @ b64,
            Missing[ "NoContent" ],
            Infinity
        ],
        Column[ rows_List, opts___ ] :> Column[ Replace[ rows, RawBoxes[ cell_ ] :> RawBoxes @ tcNormalizeCell @ cell, { 1 } ], opts ]
    ];

    (* The tool call cell that FormatToolCall gives for a parsed tool call (as inlineToolCall makes it): *)
    tcFormatCell[ as_Association ] := tcFormatCell[ as, <| |> ];
    tcFormatCell[ as_Association, info_Association ] :=
        Wolfram`Chatbook`Formatting`Private`makeInlineToolCallCell[ FormatToolCall[ "x", as, info ], as ];

    (* Serializes formatted output back to markdown, ignoring spaces before line breaks: *)
    tcRoundTrip[ md_String ] := tcRoundTrip[ md, "Finished" ];
    tcRoundTrip[ md_String, status_String ] := StringReplace[ MarkdownRoundTrip[ md, status ], " ".. ~~ "\n" -> "\n" ];

    (* Stand-in for clickToCopy: *)
    tcWithClickToCopy // Attributes = { HoldFirst };
    tcWithClickToCopy[ eval_ ] := Block[ { Wolfram`Chatbook`Common`clickToCopy = (Style[ #1, "TCClickToCopy" ] &) }, eval ];

    (* A copy of the built-in Wolfram Language evaluator tool with a stand-in function, so it can give a tool response
       without evaluating code. It keeps the built-in name, display name, short name, icons and formatting function: *)
    tcWLTool = LLMTool @ <|
        Replace[ Wolfram`Chatbook`$DefaultTools[ "WolframLanguageEvaluator" ], HoldPattern @ LLMTool[ as_, ___ ] :> as ],
        "Function" -> ("Out[1]= 2" &)
    |>;

    tcWLResponse = GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> { tcWLTool } |>,
        LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "1+1" }, "code" ]
    ];

    (* The response of a built-in tool with the given output: *)
    tcBuiltInResponse[ name_String, parameters_List, output_ ] := With[
        {
            tool = LLMTool @ <|
                Replace[ Wolfram`Chatbook`$DefaultTools[ name ], HoldPattern @ LLMTool[ as_, ___ ] :> as ],
                "Function" -> (output &)
            |>
        },
        GenerateLLMToolResponse[
            LLMConfiguration @ <| "Tools" -> { tool } |>,
            LLMToolRequest[ tool[ "Name" ], parameters, name ]
        ]
    ];

    (* A custom tool that gives its input as the result, with the default ("Inherited") formatting function: *)
    tcEchoTool = Replace[
        LLMTool[ "echo_tool", { "x" -> "String" }, #x & ],
        HoldPattern @ LLMTool[ as_, rest___ ] :>
            LLMTool[ <| as, "DisplayName" -> "Echo Tool", "FormattingFunction" -> Inherited |>, rest ]
    ];

    tcEchoResponse = GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> { tcEchoTool } |>,
        LLMToolRequest[ "echo_tool", { "x" -> "hi **there**" }, "echo" ]
    ];

    (* A custom tool with a parameter that only takes integers: *)
    tcIntegerTool = LLMTool[ { "integer_tool", "Adds one" }, { "n" -> "Integer" }, #n + 1 & ];

    (* When a tool can't be called, LLMFunctions 2.4 (Wolfram 16.0) gives a response that holds a Failure instead of
       the tool's output. Earlier versions give the Failure itself, and their LLMToolResponse constructor rejects the
       Failure, so these responses are constructed without it: *)
    tcFailedResponse[ request_, tool_, parameters_, failure_ ] := System`Private`ConstructNoEntry[
        LLMToolResponse,
        <| "Request" -> request, "Tool" -> tool, "InterpretedParameterValues" -> parameters, "Output" -> failure |>
    ];

    $tcParameterFailure = Failure[ "InvalidLLMToolParameter", <|
        "MessageTemplate"   -> "In the parameter \"`1`\", could not interpret value \"`2`\" with the interpreter type `3`.",
        "MessageParameters" -> { "n", "abc", "Integer" }
    |> ];

    (* A parameter that can't be interpreted: *)
    $tcBadParameterResponse = tcFailedResponse[
        LLMToolRequest[ "integer_tool", { "n" -> "abc" }, "integer" ],
        tcIntegerTool,
        $tcParameterFailure,
        $tcParameterFailure
    ];

    (* A tool that doesn't exist: *)
    $tcUnknownToolResponse = tcFailedResponse[
        LLMToolRequest[ "nope", { "n" -> "1" }, "nope" ],
        Missing[ "ToolNotAvailable", "nope" ],
        Missing[ "ToolNotAvailable", "nope" ],
        Failure[ "InvalidLLMToolRequestName", <|
            "MessageTemplate"   -> "No tool with name `1` found from tool list.",
            "MessageParameters" -> { "nope" }
        |> ]
    ];

    (* The tags of the Failures in the failed tool calls of formatted output: *)
    tcFailureTags[ md_String ] := Cases[
        tcCells @ md,
        Cell[ BoxData @ FrameBox[ InterpretationBox[ _, Failure[ tag_, _ ], ___ ], ___ ], "FailedToolCall", ___ ] :> tag
    ];

    (* Handler data for the "Simple" tool method, where tools are called with commands like "/wl": *)
    $tcSimpleMethod = <|
        "ToolShortNames"       -> <| "wl" -> tcWLTool, "wa" -> Wolfram`Chatbook`$DefaultTools[ "WolframAlpha" ] |>,
        "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |>
    |>;
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Definitions"
]

VerificationTest[
    { Head @ tcWLTool, Head @ tcWLResponse, Head @ tcEchoTool, tcEchoResponse[ "Output" ], tcWLResponse[ "Output" ] },
    { LLMTool, LLMToolResponse, LLMTool, "hi **there**", "Out[1]= 2" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Definitions-Tools"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TOOLCALL Syntax*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Finished Tool Calls*)

(* A tool call from "TOOLCALL:" up to and including "ENDRESULT(id)" becomes a single "InlineToolCall" cell between
   the text before and after it. The blank lines around it are reduced to single line breaks: *)
VerificationTest[
    tcStyles[ "Before\n\n" <> tcWebFetcher[ "tc0001" ] <> "\n\nAfter" ],
    { "Before\n", "InlineToolCall", "\nAfter" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-Items"
]

(* When the ID isn't in the tool evaluation results (e.g. in a new session), the tool call is parsed from its text.
   The cell keeps the raw tool call text (used for serialization), the tool name as written, the display
   name of the matching tool, and the text between "TOOLCALL:" and "RESULT" as "Parameters" (this includes the tool
   name and the ENDARGUMENTS/ENDTOOLCALL lines). Icons are not stored: *)
VerificationTest[
    tcTags[ "Before\n\n" <> tcWebFetcher[ "tc0002" ] <> "\n\nAfter" ],
    KeySort @ <|
        "Name"        -> "web_fetcher",
        "DisplayName" -> "Web Fetcher",
        "Label"       -> tcDefaultLabels[ "WebFetcher" ],
        "ToolCall"    -> tcWebFetcher[ "tc0002" ],
        "Parameters"  -> $tcWebFetcherQuery
    |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-TaggingRules"
]

(* The tool call text and the parameters can be large, so they're only in the template, not in the tagging rules. They
   aren't in the streaming display at all: *)
VerificationTest[
    With[
        {
            keys = Function[ { md, status },
                Cases[ tcCells[ md, status ], Cell[ ___, TaggingRules -> tags_, ___ ] :> Sort @ Keys @ tags ]
            ],
            md = tcWebFetcher[ "tc0012" ]
        },
        {
            keys[ md, "Finished" ],
            Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True }, keys[ StringDelete[ md, "RESULT" ~~ ___ ], "Finished" ] ],
            keys[ md, "Streaming" ],
            FreeQ[ tcCells[ md, "Streaming" ], s_String /; StringContainsQ[ s, "https://example.com" ] ]
        }
    ],
    { { { "DisplayName", "Label", "Name" } }, { { "DisplayName", "Label", "Name" } }, { { "DisplayName", "Label", "Name" } }, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Text-Not-In-TaggingRules-GH#2138"
]

(* Cells of earlier versions have the tool call text and the parameters in the tagging rules, and serialize the same way: *)
VerificationTest[
    With[
        {
            old = Cell[
                BoxData @ TemplateBox[ { "WebFetcher", "Web Fetcher", "\"in\"", "\"out\"", "Finished" }, "ChatToolCall" ],
                "InlineToolCall",
                TaggingRules -> <| "Name" -> "web_fetcher", "ToolCall" -> "raw text", "Parameters" -> "query" |>
            ]
        },
        { Wolfram`Chatbook`Common`toolCallCellData @ old, CellToString @ Cell[ TextData @ { "A\n", old }, "ChatOutput" ] }
    ],
    { <| "Name" -> "web_fetcher", "ToolCall" -> "raw text", "Parameters" -> "query" |>, "A\nraw text" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Text-Of-Earlier-Versions"
]

(* The front end reads "\r\n" in a template argument as two line breaks: *)
VerificationTest[
    tcTemplateArgs @ tcFormatCell @ <| "Name" -> "t", "ToolCall" -> "a\r\nb", "Parameters" -> <| "x" -> "c\r\nd" |>, "Result" -> "r" |> // Last,
    <| "ToolCall" -> "a\nb", "Parameters" -> <| "x" -> "c\nd" |> |>,
    SameTest -> SameQ,
    TestID   -> "ToolCalls-Text-Line-Endings"
]

(* A finished tool call is a closed opener with the tool's icon, labeled with the tool's default label (from the
   tagging rules, see ToolCalls-Full-TaggingRules): *)
VerificationTest[
    tcLabel @ First @ tcCells[ "Before\n\n" <> tcWebFetcher[ "tc0003" ] <> "\n\nAfter" ],
    <|
        "State"    -> False,
        "Label"    -> "FormattingToolLabelDoneWebFetcher",
        "Name"     -> None,
        "Icon"     -> "ToolIconCallWebFetcher",
        "Progress" -> False
    |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-Label"
]

(* A finished tool call is a "ChatToolCall" template, whose arguments are the icon name, the display name, the input
   and output boxes, the state, and the raw text and parameters (the Raw tab shows the raw text): *)
VerificationTest[
    tcTemplateArgs @ First @ tcCells @ tcWebFetcher[ "tc0004" ],
    {
        "WebFetcher",
        "Web Fetcher",
        Cell[ $tcWebFetcherQuery, "Program", ___ ],
        Cell[ TextData @ { "ok" }, "Text", ___ ],
        "Finished",
        <| "ToolCall" -> tcWebFetcher[ "tc0004" ], "Parameters" -> $tcWebFetcherQuery |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-Template-Arguments"
]

(* When the parameters are only known as text, "Interpreted" shows them as a "Program" cell, and the result as
   formatted markdown: *)
VerificationTest[
    tcInterpretedView @ First @ tcCells @ tcWebFetcher[ "tc0005" ],
    <|
        "Input"  -> Cell[ $tcWebFetcherQuery, "Program", OrderlessPatternSequence[ FontSize -> 0.75 * Inherited, Background -> None ] ],
        "Output" -> Cell[ TextData @ { "ok" }, "Text", Background -> None ]
    |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-Interpreted-View"
]

(* While streaming, the tool call is a static placeholder that looks like a closed opener (it has no content): *)
VerificationTest[
    {
        tcStyles[ "Before\n\n" <> tcWebFetcher[ "tc0006" ] <> "\n\nAfter", "Streaming" ],
        tcLabel @ First @ tcCells[ "Before\n\n" <> tcWebFetcher[ "tc0007" ] <> "\n\nAfter", "Streaming" ],
        tcTags[ "Before\n\n" <> tcWebFetcher[ "tc0008" ] <> "\n\nAfter", "Streaming" ],
        tcTemplateArgs @ First @ tcCells[ tcWebFetcher[ "tc0009" ], "Streaming" ]
    },
    {
        { "Before\n", "InlineToolCall", "\nAfter" },
        <|
            "State"    -> "Static",
            "Label"    -> "FormattingToolLabelDoneWebFetcher",
            "Name"     -> None,
            "Icon"     -> "ToolIconCallWebFetcher",
            "Progress" -> False
        |>,
        KeySort @ <|
            "Name"        -> "web_fetcher",
            "DisplayName" -> "Web Fetcher",
            "Label"       -> tcDefaultLabels[ "WebFetcher" ]
        |>,
        Missing[ "NoTemplate" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-Streaming"
]

(* Tool calls serialize as their raw text: *)
VerificationTest[
    tcRoundTrip[ "Before\n\n" <> tcWebFetcher[ "tc0010" ] <> "\n\nAfter" ],
    "Before\n" <> tcWebFetcher[ "tc0010" ] <> "\nAfter",
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Full-RoundTrip"
]

(* "ENDRESULT" without an ID also ends a tool call: *)
VerificationTest[
    With[ { tool = "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nRESULT\nok\nENDRESULT" },
        {
            tcStyles[ tool <> "\nAfter" ],
            tcTags[ tool <> "\nAfter" ][ "ToolCall" ] === tool,
            tcLabel[ First @ tcCells[ tool <> "\nAfter" ] ][ "Label" ]
        }
    ],
    { { "InlineToolCall", "\nAfter" }, True, "FormattingToolLabelDoneWebFetcher" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndResult-Without-ID"
]

(* An unknown tool is displayed with the name as written and the generic icon: *)
VerificationTest[
    With[ { md = "TOOLCALL: made_up_tool\n{\"x\":\"1\"}\nRESULT\nok\nENDRESULT(tc0012)\n\nDone." },
        { tcLabel @ First @ tcCells @ md, tcTags[ md ][ "DisplayName" ] }
    ],
    {
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolUsed",
            "Name"     -> "made_up_tool",
            "Icon"     -> "ToolIconCallGenericTool",
            "Progress" -> False
        |>,
        "made_up_tool"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unknown-Tool"
]

(* The tool name ends at the first line break or "{", so the JSON can be on the same line: *)
VerificationTest[
    tcTags[ "TOOLCALL: web_fetcher {\"url\":\"https://example.com\"}\nRESULT\nok\nENDRESULT(tc0013)" ][[ { "Name", "DisplayName" } ]],
    <| "Name" -> "web_fetcher", "DisplayName" -> "Web Fetcher" |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Name-Before-JSON"
]

(* Trailing whitespace after ENDRESULT is not part of the stored tool call text: *)
VerificationTest[
    tcTags[ "Before\n" <> tcWebFetcher[ "tc0014" ] <> "   \nAfter" ][ "ToolCall" ],
    tcWebFetcher[ "tc0014" ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Trailing-Whitespace-Trimmed"
]

(* A tool call doesn't have to start on its own line: *)
VerificationTest[
    tcStyles[ "See " <> tcWebFetcher[ "tc0015" ] <> " done" ],
    { "See ", "InlineToolCall", " done" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Mid-Line"
]

(* Consecutive tool calls are separate cells, one line break apart however much whitespace is between them (GH#2045),
   or none: *)
VerificationTest[
    {
        tcStyles[ "A\n\n" <> tcWebFetcher[ "tc0016" ] <> "\n\n" <> tcWebFetcher[ "tc0017" ] <> "\n\nB" ],
        tcStyles[ "A\n" <> tcWebFetcher[ "tc0018" ] <> tcWebFetcher[ "tc0019" ] <> "B" ],
        tcStyles[ "A\n" <> tcWebFetcher[ "tc0020" ] <> "\n\n\n\n" <> tcWebFetcher[ "tc0021" ] <> "B" ],
        tcRoundTrip[ "A\n\n" <> tcWebFetcher[ "tc0022" ] <> "\n\n" <> tcWebFetcher[ "tc0023" ] <> "\n\nB" ],
        tcRoundTrip[ "A\n\n" <> tcWebFetcher[ "tc0024" ] <> "\n\n\n" <> tcWebFetcher[ "tc0025" ] <> "\n\nB" ]
    },
    {
        { "A\n", "InlineToolCall", "\n", "InlineToolCall", "\nB" },
        { "A\n", "InlineToolCall", "\n", "InlineToolCall", "B" },
        { "A\n", "InlineToolCall", "\n", "InlineToolCall", "B" },
        "A\n" <> tcWebFetcher[ "tc0022" ] <> "\n" <> tcWebFetcher[ "tc0023" ] <> "\nB",
        "A\n" <> tcWebFetcher[ "tc0024" ] <> "\n" <> tcWebFetcher[ "tc0025" ] <> "\nB"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Consecutive"
]

(* A code block in a tool result doesn't end the tool call or become a separate code block: *)
VerificationTest[
    With[ { tool = "TOOLCALL: web_fetcher\n{\"url\":\"x\"}\nRESULT\n```wl\nIn[1]:= 1\n```\nENDRESULT(tc0522)" },
        { tcStyles[ tool <> "\nAfter" ], tcTags[ tool <> "\nAfter" ][ "ToolCall" ] === tool }
    ],
    { { "InlineToolCall", "\nAfter" }, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Result-With-Code-Block"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fenced Tool Calls*)

(* An opening code fence (with or without a language) directly before "TOOLCALL:" is dropped, so the tool call isn't
   shown as a code block, and the stored tool call text doesn't include it. Only the opening fence is consumed, so
   these inputs end with the tool call. *)
VerificationTest[
    {
        tcStyles[ "Text\n```\n" <> tcWebFetcher[ "tc0523" ] ],
        tcTags[ "Text\n```\n" <> tcWebFetcher[ "tc0524" ] ][ "ToolCall" ],
        tcTags[ "```json  \n" <> tcWebFetcher[ "tc0525" ] ][ "ToolCall" ]
    },
    { { "Text\n", "InlineToolCall" }, tcWebFetcher[ "tc0524" ], tcWebFetcher[ "tc0525" ] },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Fence-Prefix-Removed"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Unterminated Tool Calls*)

(* Without ENDRESULT, a tool call extends to the end of the response. Until a result arrives it's labeled "Using
   <display name>" with a progress indicator, and "Parameters" is empty since there's no RESULT yet. In finished output
   (e.g. when a response stops while a tool is evaluating), it's labeled "Cancelled <display name>" instead: *)
VerificationTest[
    With[ { md = "Before\n\nTOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\n" },
        { tcStyles @ md, tcLabel @ First @ tcCells @ md, tcTags @ md }
    ],
    {
        { "Before\n", "InlineToolCall" },
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolCancelled",
            "Name"     -> "Web Fetcher",
            "Icon"     -> "ToolIconCallWebFetcher",
            "Progress" -> False
        |>,
        KeySort @ <|
            "Name"        -> "web_fetcher",
            "DisplayName" -> "Web Fetcher",
            "Label"       -> tcDefaultLabels[ "WebFetcher" ],
            "ToolCall"    -> "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL",
            "Parameters"  -> ""
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unterminated-Finished"
]

(* While streaming, a partial tool call is shown as soon as the tool name and the start of its JSON are known: *)
VerificationTest[
    With[ { md = "Before\n\nTOOLCALL: web_fetcher\n{\"url\":\"https://exa" },
        { tcStyles[ md, "Streaming" ], tcLabel @ First @ tcCells[ md <> "m", "Streaming" ], tcTags[ md <> "mp", "Streaming" ] }
    ],
    {
        { "Before\n", "InlineToolCall" },
        <|
            "State"    -> "Static",
            "Label"    -> "FormattingToolLabelActiveWebFetcher",
            "Name"     -> None,
            "Icon"     -> "ToolIconCallWebFetcher",
            "Progress" -> True
        |>,
        KeySort @ <|
            "Name"        -> "web_fetcher",
            "DisplayName" -> "Web Fetcher",
            "Label"       -> tcDefaultLabels[ "WebFetcher" ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unterminated-Streaming"
]

(* A result that is still streaming in (no ENDRESULT yet) still shows the label in progress: *)
VerificationTest[
    With[ { md = "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\npartial result" },
        tcLabel[ First @ tcCells[ md, "Streaming" ] ][[ { "Label", "Progress" } ]]
    ],
    <| "Label" -> "FormattingToolLabelActiveWebFetcher", "Progress" -> True |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unterminated-Streaming-Result"
]

(* Partial tool calls in finished output (e.g. of a stopped chat) serialize as the text received so far: *)
VerificationTest[
    tcRoundTrip[ "Before\nTOOLCALL: web_fetcher\n{\"url\":\"ht" ],
    "Before\nTOOLCALL: web_fetcher\n{\"url\":\"ht",
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unterminated-RoundTrip"
]

(* Once the output is finished, a tool call without a result is no longer in progress, however far it got when the chat
   stopped. It's still an opener, so the text of the tool call can be viewed: *)
VerificationTest[
    tcLabel @ First @ tcCells @ # & /@ {
        "TOOLCALL: web_fetcher\n{\"url\":\"https://exa",
        "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL",
        "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\npartial result"
    },
    ConstantArray[
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolCancelled",
            "Name"     -> "Web Fetcher",
            "Icon"     -> "ToolIconCallWebFetcher",
            "Progress" -> False
        |>,
        3
    ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Cancelled-GH#575"
]

(* A tool that finished with empty output isn't cancelled, whether or not its result is still available: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                "tc0575" -> GenerateLLMToolResponse[
                    LLMConfiguration @ <| "Tools" -> { tcEchoTool } |>,
                    LLMToolRequest[ "echo_tool", { "x" -> "" }, "echo" ]
                ]
            |>
        },
        tcLabel[ First @ tcCells[ # ] ][[ { "Label", "Progress" } ]] & /@ {
            "TOOLCALL: echo_tool\n{\"x\":\"\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n\nENDRESULT(tc0575)",
            "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n\nENDRESULT(tc0576)"
        }
    ],
    {
        <| "Label" -> "FormattingToolUsed", "Progress" -> False |>,
        <| "Label" -> "FormattingToolLabelDoneWebFetcher", "Progress" -> False |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Empty-Result-Not-Cancelled-GH#575"
]

(* The labels are defined for every language, and each template has the tool name slot: *)
VerificationTest[
    Select[
        FileNames[ "ChatbookStrings.tr", FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "TextResources" }, 2 ],
        ! And[
            StringContainsQ[ ReadString @ #, "\"FormattingToolCancelledUnnamed\" ->" ],
            AllTrue[
                { "FormattingToolUsingTemplate", "FormattingToolUsedTemplate", "FormattingToolCancelledTemplate" },
                Function[ name, StringContainsQ[ ReadString @ #, "\"" <> name <> "\" -> \"" ~~ Except[ "\"" ]... ~~ "`1`" ] ]
            ]
        ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Label-TextResources-GH#575"
]

(* Before there's a "{" the tool call can't be parsed, so it only shows a "Using tool..." label without an opener (or
   "Cancelled tool call" in finished output), and only the tool call text is stored: *)
VerificationTest[
    {
        FormatMarkdown[ "TOOLCALL: web_fetcher" ],
        tcLabel[ First @ tcCells[ "TOOLCALL: web_fetch", "Streaming" ] ][ "State" ],
        tcRoundTrip[ "Text\n\nTOOLCALL: web_fetcher" ]
    },
    {
        {
            Cell[
                BoxData @ DynamicBox[ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingToolCancelledUnnamed" ], _ ], ___ ],
                "InlineToolCall",
                OrderlessPatternSequence[ Background -> None, TaggingRules -> <| "ToolCall" -> "TOOLCALL: web_fetcher" |> ]
            ]
        },
        "Loading",
        "Text\nTOOLCALL: web_fetcher"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-No-Arguments-Loading"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Neighboring Constructs*)

(* Tool calls are separated from neighboring blocks by single line breaks, and the blocks are still formatted: *)
VerificationTest[
    {
        tcStyles[ "## Heading\n" <> tcWebFetcher[ "tc0026" ] <> "\nText" ],
        tcStyles[ tcWebFetcher[ "tc0027" ] <> "\n## Heading\nText" ],
        tcStyles[ "- item one\n- item two\n" <> tcWebFetcher[ "tc0028" ] <> "\nText" ],
        tcStyles[ tcWebFetcher[ "tc0029" ] <> "\n- item one\n- item two" ],
        tcStyles[ "```wl\n1+1\n```\n" <> tcWebFetcher[ "tc0030" ] <> "\nText" ],
        tcStyles[ tcWebFetcher[ "tc0031" ] <> "\n```wl\n1+1\n```" ],
        tcStyles[ "<think>hmm</think>" <> tcWebFetcher[ "tc0032" ] <> "\nAfter" ],
        tcStyles[ "**Bold** text\n" <> tcWebFetcher[ "tc0033" ] <> "\n*Italic* after" ]
    },
    {
        { "InlineSection", "\n", "InlineToolCall", "\nText" },
        { "InlineToolCall", "\n", "InlineSection", "\nText" },
        { "InlineItem", "\n", "InlineItem", "\n", "InlineToolCall", "\nText" },
        { "InlineToolCall", "\n", "InlineItem", "\n", "InlineItem" },
        { "ChatCodeBlock", "\n", "InlineToolCall", "\nText" },
        { "InlineToolCall", "\n", "ChatCodeBlock" },
        { "ThoughtsOpener", "\n", "InlineToolCall", "\nAfter" },
        {
            StyleBox[ "Bold", FontWeight -> Bold ],
            " text\n",
            "InlineToolCall",
            "\n",
            StyleBox[ "Italic", FontSlant -> Italic ],
            " after"
        }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Neighbors"
]

(* The same while streaming, and with horizontal rules: *)
VerificationTest[
    {
        tcStyles[ "## Heading\n" <> tcWebFetcher[ "tc0039" ] <> "\n- item", "Streaming" ],
        tcStyles[ "```wl\n1+1\n```\n" <> tcWebFetcher[ "tc0040" ] <> "\n```wl\n2+2\n```", "Streaming" ],
        tcStyles[ "Text\n\n---\n" <> tcWebFetcher[ "tc0041" ] <> "\n---\nText" ]
    },
    {
        { "InlineSection", "\n", "InlineToolCall", "\n", "InlineItem" },
        { "ChatCodeBlock", "\n", "InlineToolCall", "\n", "ChatCodeBlock" },
        { "Text\n", "MarkdownDelimiter", "\n", "InlineToolCall", "\n", "MarkdownDelimiter", "\nText" }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Neighbors-Streaming-And-Delimiters"
]

(* Tool calls and "/retry" inside think tags are not formatted; they stay as text in the thoughts: *)
VerificationTest[
    Replace[
        FormatMarkdown[ "<think>" <> tcWebFetcher[ "tc0034" ] <> "\nBad.\n/retry</think>After" ],
        Cell[ BoxData @ TemplateBox[ { text_, ___ }, name_String ], ___ ] :> { name, NormalizeTextData @ text },
        { 1 }
    ],
    { { "ThoughtsOpener", TextData @ { tcWebFetcher[ "tc0034" ] <> "\nBad.\n/retry" } }, "\nAfter" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Inside-Thinking-Not-Formatted"
]

(* Escaped markdown characters elsewhere in the response take a different formatting path, which gives the same
   result around tool calls: *)
VerificationTest[
    {
        tcStyles[ "Intro\n\n" <> tcWebFetcher[ "tc0035" ] <> "\n\nCost \\$5." ],
        tcStyles[ "Intro\n\n" <> tcWebFetcher[ "tc0036" ] <> "\n\nCost \\$5.", "Streaming" ],
        tcTags[ "Cost \\$5.\n\nTOOLCALL: web_fetcher\n{\"url\":\"y\"}\nENDARGUMENTS\nENDTOOLCALL\n", "Streaming" ]
    },
    {
        { "Intro\n", "InlineToolCall", "\nCost $5." },
        { "Intro\n", "InlineToolCall", "\nCost $5." },
        KeySort @ <|
            "Name"        -> "web_fetcher",
            "DisplayName" -> "Web Fetcher",
            "Label"       -> tcDefaultLabels[ "WebFetcher" ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Escaped-Text-Equivalent"
]

(* Non-ASCII text in and around tool calls is kept as is, in the display and in serialization: *)
VerificationTest[
    With[
        {
            md = StringJoin[
                "R\[EAcute]sum\[EAcute] \[Sum] \:65e5\:672c\:8a9e\n\n",
                "TOOLCALL: web_fetcher\n{\"url\":\"https://\:4f8b\:3048.jp/caf\[EAcute]\"}\nENDARGUMENTS\nENDTOOLCALL\n",
                "RESULT\n\[CapitalOmega] ok \[Checkmark]\nENDRESULT(tc0037)\n\nDone \[Checkmark]"
            ]
        },
        {
            tcStyles @ md,
            tcTags[ md ][ "ToolCall" ],
            tcInterpretedView[ First @ tcCells @ md ][ "Output" ],
            tcRoundTrip @ md
        }
    ],
    {
        { "R\[EAcute]sum\[EAcute] \[Sum] \:65e5\:672c\:8a9e\n", "InlineToolCall", "\nDone \[Checkmark]" },
        "TOOLCALL: web_fetcher\n{\"url\":\"https://\:4f8b\:3048.jp/caf\[EAcute]\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n\[CapitalOmega] ok \[Checkmark]\nENDRESULT(tc0037)",
        Cell[ TextData @ { "\[CapitalOmega] ok \[Checkmark]" }, "Text", Background -> None ],
        StringJoin[
            "R\[EAcute]sum\[EAcute] \[Sum] \:65e5\:672c\:8a9e\n",
            "TOOLCALL: web_fetcher\n{\"url\":\"https://\:4f8b\:3048.jp/caf\[EAcute]\"}\nENDARGUMENTS\nENDTOOLCALL\n",
            "RESULT\n\[CapitalOmega] ok \[Checkmark]\nENDRESULT(tc0037)\nDone \[Checkmark]"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Unicode"
]

(* The LLM may write "\r\n" line breaks, while Chatbook appends the tool result with "\n". The tool call is still
   recognized, and its result is parsed (so it's labeled "Used"). The stored tool call text has "\n" line breaks: *)
VerificationTest[
    With[
        {
            tool = StringJoin[
                "TOOLCALL: web_fetcher\r\n{\"url\":\"https://example.com\"}\r\n",
                "ENDARGUMENTS\nENDTOOLCALL\nRESULT\nok\nENDRESULT(tc0038)"
            ]
        },
        {
            Count[ FormatMarkdown[ "A\r\n\r\n" <> tool <> "\n\nB" ], Cell[ _, "InlineToolCall", ___ ] ],
            tcLabel @ First @ tcCells[ "A\r\n\r\n" <> tool <> "\n\nB" ],
            tcTags[ "A\r\n\r\n" <> tool <> "\n\nB" ][ "ToolCall" ] === StringReplace[ tool, "\r\n" -> "\n" ]
        }
    ],
    {
        1,
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolLabelDoneWebFetcher",
            "Name"     -> None,
            "Icon"     -> "ToolIconCallWebFetcher",
            "Progress" -> False
        |>,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Mixed-Line-Endings"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Simple Tool Calls*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Recognition*)

(* A line with only "/command" starts a simple tool call, which is recognized when it has an ENDRESULT, even without
   a registered tool. Without the "Simple" tool method and tool evaluation results, it can't be parsed, so it shows
   the "Using tool..." label in finished output too: *)
VerificationTest[
    With[ { tool = "/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(tc0101)" },
        {
            tcStyles[ "Text\n" <> tool <> "\nAfter" ],
            tcTags[ "Text\n" <> tool <> "\nAfter" ],
            tcLabel[ First @ tcCells[ "Text\n" <> tool <> "\nAfter" ] ][ "State" ],
            tcRoundTrip[ "Text\n" <> tool <> "\nAfter" ]
        }
    ],
    {
        { "Text\n", "InlineToolCall", "\nAfter" },
        <| "ToolCall" -> "/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(tc0101)" |>,
        "Loading",
        "Text\n/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(tc0101)\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-EndResult"
]

(* Without an ENDRESULT, the command must be the short name of a tool in $ChatHandlerData[ "ToolShortNames" ]. The
   tool call then extends to the end of the response (text after it is a quirk and not tested here). Other test files
   can leave $ChatHandlerData set globally, so the unregistered case sets it explicitly: *)
VerificationTest[
    {
        Block[ { Wolfram`Chatbook`$ChatHandlerData = <| |> }, tcStyles[ "Text\n/wl\n1+1\n/exec" ] ],
        Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ToolShortNames" -> <| "wl" -> tcWLTool |> |> },
            {
                tcStyles[ "Text\n/wl\n1+1\n/exec" ],
                tcTags[ "Text\n/wl\n1+1\n/exec" ],
                tcStyles[ "Text\n/wl\n1+113", "Streaming" ],
                tcLabel[ First @ tcCells[ "Text\n/wl\n1+114", "Streaming" ] ][ "State" ],
                (* Other commands are still text: *)
                tcStyles[ "Text\n/wa\nfoo\n/exec\nAfter" ]
            }
        ]
    },
    {
        { "Text\n/wl\n1+1\n/exec" },
        {
            { "Text\n", "InlineToolCall" },
            <| "ToolCall" -> "/wl\n1+1\n/exec" |>,
            { "Text\n", "InlineToolCall" },
            "Loading",
            { "Text\n/wa\nfoo\n/exec\nAfter" }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Registered-Command"
]

(* Lines that start with "/" but are not commands (or are unregistered commands without an ENDRESULT) stay as text:
   paths, commands followed by more text on the same line, a lone "/", and commands longer than 80 characters: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ToolShortNames" -> <| "wl" -> tcWLTool |> |> },
        {
            tcStyles[ "Use the path\n/usr/bin/env\nto run it." ],
            tcStyles[ "/imagine a cat\nmore" ],
            tcStyles[ "/wl is the command\nmore" ],
            tcStyles[ "/\nfoo\nENDRESULT(tc0102)" ],
            tcStyles[ "/" <> StringRepeat[ "a", 81 ] <> "\nfoo\nRESULT\nx\nENDRESULT(tc0103)" ],
            tcStyles[ "/" <> StringRepeat[ "a", 80 ] <> "\nfoo\nRESULT\nx\nENDRESULT(tc0104)" ]
        }
    ],
    {
        { "Use the path\n/usr/bin/env\nto run it." },
        { "/imagine a cat\nmore" },
        { "/wl is the command\nmore" },
        { "/\nfoo\nENDRESULT(tc0102)" },
        { "/" <> StringRepeat[ "a", 81 ] <> "\nfoo\nRESULT\nx\nENDRESULT(tc0103)" },
        { "InlineToolCall" }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Slash-Lines-Not-ToolCalls"
]

(* Whitespace before the command and spaces after it are allowed. The stored tool call text is trimmed: *)
VerificationTest[
    {
        tcStyles[ "Text\n   /wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0105)\nAfter" ],
        tcTags[ "Text\n   /wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0106)\nAfter" ],
        tcTags[ "Text\n/wl   \n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0107)\nAfter" ]
    },
    {
        { "Text\n", "InlineToolCall", "\nAfter" },
        <| "ToolCall" -> "/wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0106)" |>,
        <| "ToolCall" -> "/wl   \n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0107)" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Whitespace"
]

(* A code block that starts with an unregistered command (and has no ENDRESULT) is an ordinary code block: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = <| |> }, tcStyles[ "Code:\n```\n/wl\n1+1\n```\nAfter" ] ],
    { "Code:\n", "ChatCodeBlock", "\nAfter" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Code-Block-Not-ToolCall"
]

(* An opening code fence directly before a simple tool call is dropped, as for TOOLCALL: *)
VerificationTest[
    {
        tcStyles[ "Text\n```\n/wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0108)" ],
        tcTags[ "Text\n```wl\n/wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0109)" ]
    },
    {
        { "Text\n", "InlineToolCall" },
        <| "ToolCall" -> "/wl\n1+1\n/exec\nRESULT\nx\nENDRESULT(tc0109)" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Fence-Prefix-Removed"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Simple Tool Method*)

(* With the "Simple" tool method, simple tool calls are parsed with the registered tool: the label shows its display
   name and icon, and the parameters are parsed from the lines between the command and "/exec" (the code keeps its
   trailing line break). Without a result it's labeled "Cancelled" in finished output: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        tcWithClickToCopy @ With[ { md = "Text\n/wl\n1+1\n/exec" },
            { tcStyles @ md, tcLabel @ First @ tcCells @ md, tcTags @ md }
        ]
    ],
    {
        { "Text\n", "InlineToolCall" },
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolCancelled",
            "Name"     -> "Wolfram Language Evaluator",
            "Icon"     -> "ToolIconCallWolframLanguageEvaluator",
            "Progress" -> False
        |>,
        KeySort @ <|
            "Name"        -> "WolframLanguageEvaluator",
            "DisplayName" -> "Wolfram Language Evaluator",
            "Label"       -> tcDefaultLabels[ "WolframLanguageEvaluator" ],
            "ToolCall"    -> "/wl\n1+1\n/exec",
            "Parameters"  -> <| "code" -> "1+1\n" |>
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Unterminated"
]

(* With a result, it's labeled "Used". The parameters are shown in a grid with the default formatter (clickToCopy),
   and the result is formatted as markdown: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        tcWithClickToCopy @ With[ { md = "Text\n/wl\n1+1\n/exec\nRESULT\nOut[1]= **2**\nENDRESULT(tc0110)\nAfter" },
            {
                tcStyles @ md,
                tcLabel[ First @ tcCells @ md ][[ { "State", "Label", "Progress" } ]],
                tcTags[ md ][ "ToolCall" ],
                tcInterpretedView @ First @ tcCells @ md
            }
        ]
    ],
    {
        { "Text\n", "InlineToolCall", "\nAfter" },
        <| "State" -> False, "Label" -> "FormattingToolLabelDoneWolframLanguageEvaluator", "Progress" -> False |>,
        "/wl\n1+1\n/exec\nRESULT\nOut[1]= **2**\nENDRESULT(tc0110)",
        <|
            "Input"  -> { { "\"code\"", StyleBox[ "\"1+1\\n\"", "TCClickToCopy", ___ ] } },
            "Output" -> Cell[ TextData @ { "Out[1]= ", StyleBox[ "2", FontWeight -> Bold ] }, "Text", Background -> None ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Result"
]

(* While streaming, parsed simple tool calls are static placeholders. Until "/exec", the code is still being written: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        {
            tcLabel @ First @ tcCells[ "Text\n/wl\n1+115\n/exec\nRESULT\nOut[1]= 116\n", "Streaming" ],
            tcTags[ "Text\n/wl \n", "Streaming" ]
        }
    ],
    {
        <|
            "State"    -> "Static",
            "Label"    -> "FormattingToolLabelActiveWolframLanguageEvaluator",
            "Name"     -> None,
            "Icon"     -> "ToolIconCallWolframLanguageEvaluator",
            "Progress" -> True
        |>,
        KeySort @ <|
            "Name"        -> "WolframLanguageEvaluator",
            "DisplayName" -> "Wolfram Language Evaluator",
            "Label"       -> tcDefaultLabels[ "WolframLanguageEvaluator", "FormattingToolLabelWritingWolframLanguageEvaluator" ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Streaming"
]

(* In a streaming display, which gives the open state, a simple tool call can be opened once its first argument has
   arrived. Until then, it's the static placeholder (GH#2013): *)
VerificationTest[
    Module[ { open = False },
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData              = $tcSimpleMethod,
                Wolfram`Chatbook`Common`$streamingToolCallOpen = Hold @ open
            },
            tcLabel[ First @ tcCells[ #, "Streaming" ] ][ "State" ] & /@ { "Text GH#2013\n/wl\n", "Text\n/wl\n1+2013" }
        ]
    ],
    { "Static", StyleBox },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Streaming-No-Arguments-GH#2013"
]

(* Tools with several parameters take them one per line, or by name: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        tcWithClickToCopy @ {
            tcTags[ "/wa\npopulation of France\n/exec" ][[ { "Name", "DisplayName", "Parameters" } ]],
            tcTags[ "/wa\nquery: population of France\n/exec" ][ "Parameters" ]
        }
    ],
    {
        <|
            "Name"        -> "WolframAlpha",
            "DisplayName" -> "Wolfram|Alpha",
            "Parameters"  -> <| "query" -> "population of France", "steps" -> "" |>
        |>,
        <| "query" -> "population of France", "steps" -> "" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Parameters"
]

(* An ENDRESULT makes any command a tool call, but with the "Simple" tool method a command without a registered tool
   is a failed tool call. It's shown as a framed Failure in a "FailedToolCall" cell: *)
VerificationTest[
    {
        Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
            NormalizeTextData @ FormatMarkdown[ "Text\n/zz\nfoo\n/exec\nRESULT\nx\nENDRESULT(tc0111)\nAfter" ]
        ],
        (* The same happens when there are no registered tools: *)
        Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |> |> },
            tcCells[ "/wl\n1\n/exec\nRESULT\n1\nENDRESULT(tc0112)" ]
        ]
    },
    {
        {
            "Text\n",
            Cell[
                BoxData @ FrameBox[
                    InterpretationBox[
                        _,
                        Failure[ "InvalidToolCall", KeyValuePattern[ "MessageParameters" -> { "zz" } ] ],
                        ___
                    ],
                    OrderlessPatternSequence[ BaseStyle -> "Output", FrameMargins -> 10, ImageMargins -> { { 0, 0 }, { 10, 10 } }, ___ ]
                ],
                "FailedToolCall",
                Background -> None
            ],
            "\nAfter"
        },
        {
            Cell[
                BoxData @ FrameBox[ InterpretationBox[ _, Failure[ "InvalidToolCall", _ ], ___ ], ___ ],
                "FailedToolCall",
                Background -> None
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Simple-Method-Failed"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Evaluation Results*)

(* When the ID of a tool call is in the tool evaluation results of the session, the tool call is described by the
   tool response: the tool's canonical name and display name, the interpreted parameters, and whether to show the tool
   call initially open. Icons, the formatting function and the result are not stored in the tagging rules: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0201" -> tcEchoResponse |> },
        With[ { md = "Text\n\nTOOLCALL: echo_tool\n{\"x\":\"hi **there**\"}\nRESULT\nhi **there**\nENDRESULT(tc0201)\n\nAfter" },
            tcWithClickToCopy @ { tcStyles @ md, tcTags @ md, tcLabel @ First @ tcCells @ md }
        ]
    ],
    {
        { "Text\n", "InlineToolCall", "\nAfter" },
        KeySort @ <|
            "ID"          -> "tc0201",
            "Name"        -> "EchoTool",
            "DisplayName" -> "Echo Tool",
            "ToolCall"    -> "TOOLCALL: echo_tool\n{\"x\":\"hi **there**\"}\nRESULT\nhi **there**\nENDRESULT(tc0201)",
            "Parameters"  -> <| "x" -> "hi **there**" |>,
            "Open"        -> False
        |>,
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolUsed",
            "Name"     -> "Echo Tool",
            "Icon"     -> "ToolIconCallGenericTool",
            "Progress" -> False
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-TaggingRules"
]

(* The interpreted parameters are shown in a grid, and the tool's output as formatted markdown: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0202" -> tcEchoResponse |> },
        tcWithClickToCopy @ tcInterpretedView @ First @ tcCells[
            "TOOLCALL: echo_tool\n{\"x\":\"hi **there**\"}\nRESULT\nhi **there**\nENDRESULT(tc0202)"
        ]
    ],
    <|
        "Input"  -> { { "\"x\"", StyleBox[ "\"hi **there**\"", "TCClickToCopy", ___ ] } },
        "Output" -> Cell[ TextData @ { "hi ", StyleBox[ "there", FontWeight -> Bold ] }, "Text", Background -> None ]
    |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Interpreted-View"
]

(* A built-in tool's formatting function is used for the interpreted view: the Wolfram Language evaluator shows its
   code as a code block. Cells with the "Input" style in the formatted output are changed to "Output": *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0203" -> tcWLResponse |> },
        With[ { md = "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nRESULT\nOut[1]= 2\nENDRESULT(tc0203)" },
            {
                tcTags[ md ][[ { "Name", "DisplayName", "Parameters" } ]],
                tcInterpretedView @ First @ tcCells @ md
            }
        ]
    ],
    {
        <|
            "Name"        -> "WolframLanguageEvaluator",
            "DisplayName" -> "Wolfram Language Evaluator",
            "Parameters"  -> <| "code" -> "1+1" |>
        |>,
        <|
            "Input" -> {
                {
                    "\"code\"",
                    Cell[
                        BoxData @ TemplateBox[ { Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "ChatCode", "Input", ___ ], "Wolfram" }, "ChatCodeBlockTemplate" ],
                        "ChatCodeBlock"
                    ]
                }
            },
            "Output" -> Cell[ BoxData[ "\"Out[1]= 2\"" ], "Output" ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Builtin-Formatter"
]

(* Simple tool calls ("/wl" ... "/exec") are looked up by their ID the same way, with or without the "Simple" tool
   method: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                "tc0208" -> tcWLResponse,
                "tc0209" -> tcWLResponse,
                "tc0210" -> tcWLResponse
            |>
        },
        With[ { md = "Text\n/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(" <> # <> ")\nAfter" & },
            {
                tcStyles @ md[ "tc0208" ],
                tcTags @ md[ "tc0208" ],
                tcLabel @ First @ tcCells @ md[ "tc0208" ],
                Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
                    tcTags[ md[ "tc0209" ] ][[ { "ID", "Name", "Parameters" } ]]
                ],
                tcRoundTrip @ md[ "tc0210" ]
            }
        ]
    ],
    {
        { "Text\n", "InlineToolCall", "\nAfter" },
        KeySort @ <|
            "ID"          -> "tc0208",
            "Name"        -> "WolframLanguageEvaluator",
            "DisplayName" -> "Wolfram Language Evaluator",
            "Label"       -> tcDefaultLabels[ "WolframLanguageEvaluator" ],
            "ToolCall"    -> "/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(tc0208)",
            "Parameters"  -> <| "code" -> "1+1" |>,
            "Open"        -> False
        |>,
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolLabelDoneWolframLanguageEvaluator",
            "Name"     -> None,
            "Icon"     -> "ToolIconCallWolframLanguageEvaluator",
            "Progress" -> False
        |>,
        <| "ID" -> "tc0209", "Name" -> "WolframLanguageEvaluator", "Parameters" -> <| "code" -> "1+1" |> |>,
        "Text\n/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(tc0210)\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Simple-Syntax"
]

(* While streaming, tool calls with evaluation results are static placeholders too: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0204" -> tcWLResponse |> },
        tcLabel @ First @ tcCells[
            "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nRESULT\nOut[1]= 2\nENDRESULT(tc0204)",
            "Streaming"
        ]
    ],
    <|
        "State"    -> "Static",
        "Label"    -> "FormattingToolLabelDoneWolframLanguageEvaluator",
        "Name"     -> None,
        "Icon"     -> "ToolIconCallWolframLanguageEvaluator",
        "Progress" -> False
    |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Streaming"
]

(* The "OpenToolCallBoxes" setting ($openToolCallBoxes) makes openers initially open, but only for tool calls with
   evaluation results: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0205" -> tcWLResponse |>,
            Wolfram`Chatbook`Common`$openToolCallBoxes = True
        },
        {
            With[ { md = "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nRESULT\nOut[1]= 2\nENDRESULT(tc0205)" },
                { tcLabel[ First @ tcCells @ md ][ "State" ], tcTags[ md ][ "Open" ] }
            ],
            tcLabel[ First @ tcCells @ tcWebFetcher[ "tc0206" ] ][ "State" ]
        }
    ],
    { { True, True }, False },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Open"
]

(* A Failure in the evaluation results gives a failed tool call: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                "tc0207" -> Failure[ "Oops", <| "MessageTemplate" -> "Something went wrong" |> ]
            |>
        },
        tcCells[ "TOOLCALL: echo_tool\n{\"x\":\"1\"}\nRESULT\nfail\nENDRESULT(tc0207)" ]
    ],
    {
        Cell[
            BoxData @ FrameBox[ InterpretationBox[ _, Failure[ "Oops", _ ], ___ ], ___ ],
            "FailedToolCall",
            Background -> None
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Failure"
]

(* A response for a tool that couldn't be called (Wolfram 16.0) also gives a failed tool call, and the text after it is
   kept: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                "tc0212" -> $tcBadParameterResponse,
                "tc0213" -> $tcUnknownToolResponse
            |>
        },
        {
            tcStyles[ "Text\n\nTOOLCALL: integer_tool\n{\"n\":\"abc\"}\nRESULT\nfail\nENDRESULT(tc0212)\n\nAfter" ],
            tcFailureTags[ "TOOLCALL: integer_tool\n{\"n\":\"abc\"}\nRESULT\nfail\nENDRESULT(tc0212)" ],
            tcFailureTags[ "TOOLCALL: nope\n{\"n\":\"1\"}\nRESULT\nfail\nENDRESULT(tc0213)" ]
        }
    ],
    { { "Text\n", "FailedToolCall", "\nAfter" }, { "InvalidLLMToolParameter" }, { "InvalidLLMToolRequestName" } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Failed-Response-GH#1898"
]

(* The text of web pages and files isn't markdown, so it's shown as it is. That's the same whether the tool call has an
   evaluation result, or is only known as text (e.g. in a chat from an earlier session): *)
VerificationTest[
    With[ { text = "# of sites: *10*\n$12 per month - $10 with yearly billing" },
        Block[
            {
                Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                    "tc0214" -> tcBuiltInResponse[ "WebFetcher", { "url" -> "https://example.com", "format" -> "Plaintext" }, text ]
                |>
            },
            tcWithClickToCopy[
                tcInterpretedView[ First @ tcCells[ "TOOLCALL: " <> #1 <> "\nRESULT\n" <> text <> "\nENDRESULT(" <> #2 <> ")" ] ][ "Output" ] & @@@ {
                    { "web_fetcher\n{\"url\":\"https://example.com\"}", "tc0214" },
                    { "web_fetcher\n{\"url\":\"https://example.com\"}", "tc0215" },
                    { "web_searcher\n{\"query\":\"prices\"}"           , "tc0216" },
                    { "file_reader\n{\"Path\":\"prices.txt\"}"         , "tc0217" }
                }
            ]
        ]
    ],
    {
        Repeated[
            Cell[ TextData @ { "# of sites: *10*\n$12 per month - $10 with yearly billing" }, "Text", Background -> None ],
            { 4 }
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Web-Results-Plain-Text"
]

(* Embedded boxes (linear syntax) in the text of a tool call are shown as they were written, in the parameters too: *)
VerificationTest[
    With[ { text = "a \!\(\*SuperscriptBox[x, 2]\)" },
        Block[
            {
                Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                    "tc0220" -> tcBuiltInResponse[ "WebSearcher", { "query" -> text }, text ],
                    "tc0221" -> tcBuiltInResponse[
                        "WebSearcher",
                        { "query" -> text },
                        <| "Result" -> Dataset @ { <| "Snippet" -> text |> }, "String" -> text |>
                    ]
                |>
            },
            tcWithClickToCopy @ Map[
                Function[
                    With[ { cell = First @ tcCells[ "TOOLCALL: " <> # ] },
                        {
                            FreeQ[ cell, _String? (StringContainsQ[ "\*SuperscriptBox" ]) ],
                            Not @* FreeQ[ _String? (StringContainsQ[ "\\*SuperscriptBox[x, 2]" ]) ] /@ tcInterpretedView @ cell
                        }
                    ]
                ],
                {
                    "web_searcher\n{\"query\":\"" <> text <> "\"}\nRESULT\n" <> text <> "\nENDRESULT(tc0220)",
                    "web_searcher\n{\"query\":\"" <> text <> "\"}\nRESULT\n" <> text <> "\nENDRESULT(tc0221)",
                    "echo_tool\n{\"x\":\"" <> text <> "\"}\nRESULT\n" <> text <> "\nENDRESULT(tc0222)"
                }
            ]
        ]
    ],
    { Repeated[ { True, <| "Input" -> True, "Output" -> True |> }, { 3 } ] },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Linear-Syntax"
]

(* The results of a web search are shown as a table, and a page that can't be read as a Failure: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$toolEvaluationResults = <|
                "tc0218" -> tcBuiltInResponse[
                    "WebSearcher",
                    { "query" -> "prices" },
                    <| "Result" -> Dataset @ { <| "Snippet" -> "*10*" |> }, "String" -> "*10*" |>
                ],
                "tc0219" -> tcBuiltInResponse[
                    "WebFetcher",
                    { "url" -> "https://example.com", "format" -> "Plaintext" },
                    <| "Result" -> Failure[ "WebFetchFailed", <| "MessageTemplate" -> "Not found" |> ], "String" -> "Not found" |>
                ]
            |>
        },
        tcWithClickToCopy @ {
            tcInterpretedView[ First @ tcCells[ "TOOLCALL: web_searcher\n{\"query\":\"prices\"}\nRESULT\n*10*\nENDRESULT(tc0218)" ] ][ "Output" ],
            tcInterpretedView[ First @ tcCells[ "TOOLCALL: web_fetcher\n{\"url\":\"x\"}\nRESULT\nNot found\nENDRESULT(tc0219)" ] ][ "Output" ]
        }
    ],
    { boxes_TagBox /; ! FreeQ[ boxes, "Snippet" ], RowBox @ { TagBox[ "Failure", "SummaryHead" ], ___ } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Web-Results-Table-And-Failure"
]

(* The model gets the Failure's message as the tool's result: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`toolResponseString /@ { $tcBadParameterResponse, $tcUnknownToolResponse },
    {
        "In the parameter \"n\", could not interpret value \"abc\" with the interpreter type Integer.",
        "No tool with name nope found from tool list."
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Failed-Response-String-GH#1898"
]

(* The same with the response that LLMFunctions gives (the Failure itself before Wolfram 16.0): *)
VerificationTest[
    With[
        {
            response = GenerateLLMToolResponse[
                LLMConfiguration @ <| "Tools" -> { tcIntegerTool } |>,
                LLMToolRequest[ "integer_tool", { "n" -> "abc" }, "integer" ]
            ]
        },
        {
            Wolfram`Chatbook`SendChat`Private`toolResponseString @ response,
            Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0214" -> response |> },
                tcStyles[ "TOOLCALL: integer_tool\n{\"n\":\"abc\"}\nRESULT\nfail\nENDRESULT(tc0214)" ]
            ]
        }
    ],
    { "In the parameter \"n\", could not interpret value \"abc\" with the interpreter type Integer.", { "FailedToolCall" } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Failed-Response-LLMFunctions-GH#1898"
]

(* A tool that was called and gave a Failure as its output is a normal tool call, and its result is the Failure itself
   (not only its message): *)
VerificationTest[
    With[
        {
            response = GenerateLLMToolResponse[
                LLMConfiguration @ <|
                    "Tools" -> {
                        LLMTool[
                            { "failing_tool", "Fails" },
                            { "n" -> "Integer" },
                            Failure[ "Oops", <| "MessageTemplate" -> "Something went wrong" |> ] &
                        ]
                    }
                |>,
                LLMToolRequest[ "failing_tool", { "n" -> "1" }, "failing" ]
            ]
        },
        {
            Wolfram`Chatbook`SendChat`Private`toolResponseString @ response,
            Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0215" -> response |> },
                tcStyles[ "TOOLCALL: failing_tool\n{\"n\":\"1\"}\nRESULT\nfail\nENDRESULT(tc0215)" ]
            ]
        }
    ],
    { _String? (StringStartsQ[ "Failure[\"Oops\"" ]), { "InlineToolCall" } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Evaluation-Results-Failure-Output-GH#1898"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FormatToolCall*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Labels*)

(* FormatToolCall gives the boxes of a tool call template for a parsed tool call. Without a "DisplayName", the "Name"
   is shown as capitalized words (underscores become spaces, and anything after whitespace or "{" is dropped): *)
VerificationTest[
    {
        FormatToolCall[ "x", <| "Name" -> "my_cool_tool", "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ],
        tcLabel @ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "my_cool_tool", "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ],
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> " my_cool_tool {\"a\":1}", "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ] ][ "Name" ],
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "my_cool_tool\nmore", "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ] ][ "Name" ],
        (* A "DisplayName" string is used as is: *)
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "my_cool_tool", "DisplayName" -> "Shiny", "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ] ][ "Name" ],
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "my_cool_tool", "DisplayName" -> Missing[ "NotFound" ], "Result" -> "done", "ToolCall" -> "x", "Parameters" -> "q" |> ] ][ "Name" ]
    },
    {
        RawBoxes @ TemplateBox[ { "GenericTool", "My Cool Tool", _, _, "Finished", <| "ToolCall" -> "x", "Parameters" -> "q" |> }, "ChatToolCall" ],
        <|
            "State"    -> False,
            "Label"    -> "FormattingToolUsed",
            "Name"     -> "My Cool Tool",
            "Icon"     -> "ToolIconCallGenericTool",
            "Progress" -> False
        |>,
        "My Cool Tool",
        "My Cool Tool",
        "Shiny",
        "My Cool Tool"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Name"
]

(* While streaming, an explicitly empty "Result" means the tool is still running: "Using" with a progress indicator.
   In finished output it's "Cancelled". A missing "Result" is shown as "Used": *)
VerificationTest[
    {
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "", "ToolCall" -> "x", "Parameters" -> "q" |> ] ][[ { "State", "Label", "Progress" } ]],
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "" |>, <| "Status" -> "Streaming" |> ] ][[ { "State", "Label", "Progress" } ]],
        tcLabel[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t" |>, <| "Status" -> "Streaming" |> ] ][[ { "State", "Label", "Progress" } ]]
    },
    {
        <| "State" -> False, "Label" -> "FormattingToolCancelled", "Progress" -> False |>,
        <| "State" -> "Static", "Label" -> "FormattingToolUsing", "Progress" -> True |>,
        <| "State" -> "Static", "Label" -> "FormattingToolUsed", "Progress" -> False |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Using"
]

(* The "Status" determines whether it's a template or a static placeholder. Without the third argument, it depends on
   whether the output is streaming ($dynamicText). A third argument without "Status" means "Finished": *)
VerificationTest[
    {
        Head @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "r" |>, <| "Status" -> "Streaming" |> ],
        Head @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "r", "ToolCall" -> "x", "Parameters" -> "q" |>, <| "Status" -> "Finished" |> ],
        Block[ { Wolfram`Chatbook`Common`$dynamicText = True }, Head @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "r" |> ] ],
        Block[ { Wolfram`Chatbook`Common`$dynamicText = False }, Head @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "r", "ToolCall" -> "x", "Parameters" -> "q" |> ] ],
        Block[ { Wolfram`Chatbook`Common`$dynamicText = True }, Head @ FormatToolCall[ "x", <| "Name" -> "t", "Result" -> "r", "ToolCall" -> "x", "Parameters" -> "q" |>, <| |> ] ]
    },
    { Deploy, RawBoxes, Deploy, RawBoxes, RawBoxes },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Status"
]

(* Without a name, the label is the "Using tool..." string resource, or "Cancelled tool call" in finished output: *)
VerificationTest[
    {
        FormatToolCall[ "x", <| |> ],
        FormatToolCall[ "x", <| "ToolCall" -> "x" |>, <| "Status" -> "Streaming" |> ]
    },
    {
        Dynamic @ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingToolCancelledUnnamed" ],
        Dynamic @ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingToolUsingLoading" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Loading"
]

(* "Open" -> True gives a tool call that is initially open. The template reads it from the cell's tagging rules: *)
VerificationTest[
    tcLabel[ tcFormatCell @ <| "Name" -> "t", "Result" -> "r", "ToolCall" -> "x", "Parameters" -> "q", "Open" -> True |> ][ "State" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Open"
]

(* A Failure is shown framed, in both states: *)
VerificationTest[
    {
        FormatToolCall[ "x", Failure[ "Oops", <| "MessageTemplate" -> "Bad" |> ] ],
        FormatToolCall[ "x", Failure[ "Oops", <| "MessageTemplate" -> "Bad" |> ], <| "Status" -> "Streaming" |> ]
    },
    {
        Framed[
            Failure[ "Oops", <| "MessageTemplate" -> "Bad" |> ],
            OrderlessPatternSequence[ BaseStyle -> "Output", FrameMargins -> 10, ImageMargins -> { { 0, 0 }, { 10, 10 } }, ___ ]
        ],
        Framed[ Failure[ "Oops", <| "MessageTemplate" -> "Bad" |> ], ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Failure"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Views*)

(* The "Raw" tab shows the tool call text, the "Interpreted" tab the parameters and result: *)
VerificationTest[
    With[ { cell = tcFormatCell @ <| "Name" -> "t", "ToolCall" -> "raw call text", "Parameters" -> "query string\nline 2", "Result" -> "res" |> },
        { tcTemplateArgs[ cell ][[ { 1, 2, 5 } ]], tcInterpretedView @ cell, tcTemplateArgs[ cell ][[ 6, "ToolCall" ]] }
    ],
    {
        { "GenericTool", "T", "Finished" },
        <|
            "Input"  -> Cell[ "query string\nline 2", "Program", OrderlessPatternSequence[ FontSize -> 0.75 * Inherited, Background -> None ] ],
            "Output" -> Cell[ TextData @ { "res" }, "Text", Background -> None ]
        |>,
        "raw call text"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Views"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Template*)

(* The template looks up the "ToolIconCall<name>" resource in the front end, so it only gets names of built-in icons:
   the tool's own icon for built-in tools, the repository icon for tools from the LLM Tool Repository, and the generic
   icon for others, including tools with a custom "CallIcon" (which can't run in the front end): *)
VerificationTest[
    Module[ { iconName, repoTool, customTool },
        iconName[ tool_ ] := Wolfram`Chatbook`Formatting`Private`toolCallIconName @ <|
            "CallIcon" -> Wolfram`Chatbook`Common`getToolCallIcon @ tool
        |>;
        repoTool   = Replace[ tcEchoTool, HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[ <| as, "Origin" -> "LLMToolRepository" |>, rest ] ];
        customTool = Replace[ tcEchoTool, HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[ <| as, "CallIcon" -> (Graphics[ { #1, Disk[ ] } ] &) |>, rest ] ];
        {
            iconName @ tcWLTool,
            iconName @ Wolfram`Chatbook`$DefaultTools[ "WebFetcher" ],
            iconName @ repoTool,
            iconName @ customTool,
            iconName @ tcEchoTool,
            Wolfram`Chatbook`Formatting`Private`toolCallIconName @ <| |>
        }
    ],
    { "WolframLanguageEvaluator", "WebFetcher", "RepositoryTool", "GenericTool", "GenericTool", "GenericTool" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Icon-Names"
]

(* The arguments of a finished tool call for a built-in tool (with its formatting function) and for a custom tool (with
   the default one): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0601" -> tcWLResponse, "tc0602" -> tcEchoResponse |> },
        tcWithClickToCopy @ {
            tcTemplateArgs @ First @ tcCells[ "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nRESULT\nOut[1]= 2\nENDRESULT(tc0601)" ],
            tcTemplateArgs @ First @ tcCells[ "TOOLCALL: echo_tool\n{\"x\":\"hi **there**\"}\nRESULT\nhi **there**\nENDRESULT(tc0602)" ]
        }
    ],
    {
        {
            "WolframLanguageEvaluator",
            "Wolfram Language Evaluator",
            TagBox[ GridBox[ { { "\"code\"", Cell[ _, "ChatCodeBlock", ___ ] } }, ___ ], "Grid" ],
            Cell[ BoxData[ "\"Out[1]= 2\"" ], "Output" ],
            "Finished",
            KeyValuePattern[ "Parameters" -> <| "code" -> "1+1" |> ]
        },
        {
            "GenericTool",
            "Echo Tool",
            TagBox[ GridBox[ { { "\"x\"", StyleBox[ "\"hi **there**\"", "TCClickToCopy", ___ ] } }, ___ ], "Grid" ],
            Cell[ TextData @ { "hi ", StyleBox[ "there", FontWeight -> Bold ] }, "Text", ___ ],
            "Finished",
            KeyValuePattern[ "Parameters" -> <| "x" -> "hi **there**" |> ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Arguments-Builtin-And-Custom"
]

(* A tool call without a result in finished output is "Cancelled": *)
VerificationTest[
    tcTemplateArgs @ First @ tcCells[ "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL" ],
    { "WebFetcher", "Web Fetcher", _, _, "Cancelled", _ },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Cancelled"
]

(* A tool call that's written while its tool is evaluated ($pendingToolCall, see writePendingToolCallInPlace) is a
   "ChatToolCallPending" template with the icon, the display name, the input boxes (the same as the finished tool
   call's), and the raw text and parameters: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True },
        Module[ { pending, finished },
            pending  = First @ tcCells[ "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL" ];
            finished = Block[ { Wolfram`Chatbook`Common`$pendingToolCall = False },
                First @ tcCells[
                    "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nx\nENDRESULT"
                ]
            ];
            { pending, pending[[ 1, 1, 1, 3 ]] === tcTemplateArgs[ finished ][[ 3 ]] }
        ]
    ],
    {
        Cell[
            BoxData @ TemplateBox[ { "WebFetcher", "Web Fetcher", Except[ "" ], KeyValuePattern[ "ToolCall" -> _String ] }, "ChatToolCallPending" ],
            "InlineToolCall",
            Background   -> None,
            TaggingRules -> KeyValuePattern[ "Name" -> "web_fetcher" ]
        ],
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Pending"
]

(* The templates update their content asynchronously, which shows a red box in place of some of the front end's images,
   such as the "+" of a summary box or an icon. So these are in a StyleBox that makes them synchronous again, and dynamic
   content that needs the main kernel isn't: *)
VerificationTest[
    Module[ { code, response, output, synchronous },
        code     = "SparseArray[<Iconize label='data'>{1, 0, 2}</Iconize>]";
        response = GenerateLLMToolResponse[
            LLMConfiguration @ <| "Tools" -> { tcWLTool } |>,
            LLMToolRequest[ "wolfram_language_evaluator", { "code" -> code }, "code" ]
        ];
        $tcIconToolCall = Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0604" -> response |> },
            First @ tcCells[ "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"" <> code <> "\"}\nRESULT\nx\nENDRESULT(tc0604)" ]
        ];
        output[ result_ ] := tcTemplateArgs[
            tcFormatCell @ <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> result |>
        ][[ 4 ]];

        (* The heads of the synchronous boxes, and whether anything else has an image from the front end's resources: *)
        synchronous[ boxes_ ] := With[ { style = DynamicBoxOptions -> { SynchronousUpdating -> True } },
            {
                Cases[ boxes, StyleBox[ box_, style ] :> Head @ box, { 0, Infinity } ],
                ! FreeQ[ boxes /. StyleBox[ _, style ] :> "", FEPrivate`FrontEndResource | "IconizedObject" ]
            }
        ];

        synchronous /@ {
            tcTemplateArgs[ $tcIconToolCall ][[ 3 ]],
            output @ SparseArray @ { 1, 0, 2 },
            output @ IconizedObject[ { 1, 0, 2 }, "data" ],
            output @ Dynamic @ $MachineName
        }
    ],
    {
        { { InterpretationBox }, False },
        { { DynamicBox, DynamicBox }, False },
        { { InterpretationBox }, False },
        { { }, False }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Synchronous-Images-GH#2147"
]

(* Some images are in the front end's own templates, so these are synchronous as a whole. An EntityClass and a
   NotebookObject are given as boxes, since they need entity data and a front end: *)
VerificationTest[
    Module[ { templates },
        (* The names of the synchronous templates in the output of a tool call: *)
        templates[ result_ ] := Cases[
            tcTemplateArgs[
                tcFormatCell @ <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> result |>
            ][[ 4 ]],
            StyleBox[ TemplateBox[ _, name_, ___ ], DynamicBoxOptions -> { SynchronousUpdating -> True } ] :> name,
            { 0, Infinity }
        ];

        templates /@ {
            RawBoxes @ TemplateBox[ { "\"Europe\"", "EntityClass[\"Country\", \"Europe\"]" }, "EntityClass" ],
            LightDarkSwitched[ Red, Blue ],
            RawBoxes @ TemplateBox[ { "\"Untitled-1\"", "x" }, "NotebookObjectUUIDsUnsaved" ],
            Root[ #^5 - # - 1 &, 1 ],
            SystemColor[ "Text" ],
            ThemeColor[ "Accent1" ],
            Quantity[ 3, "Meters" ]
        }
    ],
    {
        { "EntityClass" },
        { "LightDarkSwitched" },
        { "NotebookObjectUUIDsUnsaved" },
        { "NumericalApproximationInterp" },
        { "SystemColor" },
        { "ThemeColor" },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Synchronous-Images-Templates-GH#2190"
]

(* Inserted and copied code has the original boxes of an icon, which the notebook tools read as an <Iconize> tag: *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`getCodeBlockContent @ FirstCase[
        tcTemplateArgs[ $tcIconToolCall ][[ 3 ]],
        Cell[ _, "ChatCodeBlock", ___ ],
        Missing[ "NoCode" ],
        Infinity
    ],
    Cell[ BoxData @ RowBox @ { "SparseArray", "[", InterpretationBox[ _DynamicModuleBox, { 1, 0, 2 }, ___ ], "]" }, "Input" ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Synchronous-Images-Inserted-Code-GH#2147"
]

(* The cell only has the data, so it's much smaller than the opener it replaces (about 20,000 characters for this tool
   call, which the cloud still uses): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolEvaluationResults = <| "tc0603" -> tcWLResponse |> },
        Module[ { md, size },
            md = "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nRESULT\nOut[1]= 2\nENDRESULT(tc0603)";
            size[ cell_ ] := StringLength @ ToString[ cell, InputForm ];
            {
                size @ First @ tcCells @ md < 3000,
                size @ Block[ { Wolfram`Chatbook`Common`$cloudNotebooks = True }, First @ tcCells @ md ] > 5 * size @ First @ tcCells @ md,
                size @ Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True }, First @ tcCells[ "TOOLCALL: web_fetcher\n{\"url\":\"x\"}\nENDARGUMENTS\n" ] ] < 1000
            }
        ]
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Template-Cell-Size"
]

(* Parameters given as an association are shown as a grid of name/value rows: *)
VerificationTest[
    tcWithClickToCopy @ FirstCase[
        ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> <| "a" -> "1", "b" -> "two" |>, "Result" -> "r" |> ],
        GridBox[ { { "\"a\"", _ }, ___ }, opts___ ] :> { opts },
        Missing[ "NoGrid" ],
        Infinity
    ],
    {
        OrderlessPatternSequence[
            GridBoxAlignment -> { "Columns" -> { { Left } } },
            GridBoxDividers  -> { "Columns" -> { { True } }, "Rows" -> { { True } } },
            BaseStyle        -> { "Text", LineBreakWithin -> Automatic },
            ___
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Parameter-Grid"
]

(* The "FormattingFunction" formats parameter values (with "Parameters" and the parameter name) and the result (with
   "Result"). Inherited (or no "FormattingFunction") uses clickToCopy for parameters and formats string results as
   markdown, Automatic uses clickToCopy for both, None shows the values as they are, and any other function is used
   as is: *)
VerificationTest[
    tcWithClickToCopy @ Table[
        tcInterpretedView @ ToBoxes @ FormatToolCall[
            "x",
            Join[
                <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> <| "a" -> "1" |>, "Result" -> "res **bold**" |>,
                formatter
            ]
        ],
        { formatter, { <| |>, <| "FormattingFunction" -> Inherited |>, <| "FormattingFunction" -> Automatic |>, <| "FormattingFunction" -> None |>, <| "FormattingFunction" -> (Style[ { ## }, "Custom" ] &) |> } }
    ],
    {
        <|
            "Input"  -> { { "\"a\"", StyleBox[ "\"1\"", "TCClickToCopy", ___ ] } },
            "Output" -> Cell[ TextData @ { "res ", StyleBox[ "bold", FontWeight -> Bold ] }, "Text", Background -> None ]
        |>,
        <|
            "Input"  -> { { "\"a\"", StyleBox[ "\"1\"", "TCClickToCopy", ___ ] } },
            "Output" -> Cell[ TextData @ { "res ", StyleBox[ "bold", FontWeight -> Bold ] }, "Text", Background -> None ]
        |>,
        <|
            "Input"  -> { { "\"a\"", StyleBox[ "\"1\"", "TCClickToCopy", ___ ] } },
            "Output" -> StyleBox[ "\"res **bold**\"", "TCClickToCopy", ___ ]
        |>,
        <| "Input" -> { { "\"a\"", "\"1\"" } }, "Output" -> "\"res **bold**\"" |>,
        <|
            "Input"  -> { { "\"a\"", StyleBox[ RowBox @ { "{", RowBox @ { "\"1\"", ",", "\"Parameters\"", ",", "\"a\"" }, "}" }, "Custom", ___ ] } },
            "Output" -> StyleBox[ RowBox @ { "{", RowBox @ { "\"res **bold**\"", ",", "\"Result\"" }, "}" }, "Custom", ___ ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Formatting-Functions"
]

(* Strings are shown and copied without quotes. Hovering doesn't need the kernel, and clicking confirms the copy: *)
VerificationTest[
    Module[ { copied = { }, click },
        click = Function[
            expr,
            FirstCase[
                ToBoxes @ Wolfram`Chatbook`Common`clickToCopy @ expr,
                HoldPattern[ "MouseClicked" :> action_ ] :> action,
                Missing[ "NoAction" ],
                Infinity
            ]
        ];
        Block[
            {
                CopyToClipboard = (AppendTo[ copied, # ] &),
                Wolfram`Chatbook`Formatting`Private`attachCopiedTooltip = (AppendTo[ copied, "Confirmed" ] &)
            },
            click /@ { "1+1\n2+2", { 1, x^2 } }
        ];
        {
            copied,
            Cases[
                ToBoxes @ Wolfram`Chatbook`Common`clickToCopy[ "1+1" ],
                PaneSelectorBox[ { False -> FrameBox[ a_, ___ ], True -> FrameBox[ b_, ___ ] }, ___ ] :> { a, b },
                Infinity
            ]
        }
    ],
    { { "1+1\n2+2", "Confirmed", { 1, x^2 }, "Confirmed" }, { { "\"1+1\"", "\"1+1\"" } } },
    TestID -> "ToolCalls-ClickToCopy"
]

(* The default formatter shows non-string results as they are, and uses the "Result" of an association result: *)
VerificationTest[
    tcWithClickToCopy @ {
        tcInterpretedView[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> 42 |> ] ][ "Output" ],
        tcInterpretedView[ ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> <| "Result" -> "*it*" |> |> ] ][ "Output" ]
    },
    {
        "42",
        Cell[ TextData @ { StyleBox[ "it", FontSlant -> Italic ] }, "Text", Background -> None ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Auto-Formatter-Results"
]

(* Markdown results are fully formatted, including code blocks. Like for built-in formatters, "Input" cells are changed
   to "Output", which includes the code cells of these code blocks: *)
VerificationTest[
    tcInterpretedView[
        ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> "See:\n\n```wl\nRange[3]\n```" |> ]
    ][ "Output" ],
    Cell[
        TextData @ {
            "See:\n",
            Cell[
                BoxData @ TemplateBox[ { Cell[ BoxData[ _ ], "ChatCode", "Output", ___ ], "Wolfram" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock"
            ]
        },
        "Text",
        Background -> None
    ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Code-Block-Result"
]

(* Very large content (over 50,000 bytes) is compressed until the tool call is opened (it's decompressed by a Dynamic
   when it's displayed): *)
VerificationTest[
    With[ { boxes = ToBoxes @ FormatToolCall[ "x", <| "Name" -> "t", "ToolCall" -> "x", "Parameters" -> "q", "Result" -> Range[ 10000 ] |> ] },
        {
            tcLabel[ boxes ][[ { "State", "Label", "Name" } ]],
            ByteCount @ boxes < 50000,
            MatchQ[ tcTemplateArgs[ boxes ][[ 4 ]], _DynamicBox? (! FreeQ[ #, BaseDecode ] &) ],
            Head @ BinaryDeserialize @ BaseDecode @ FirstCase[ tcTemplateArgs[ boxes ][[ 4 ]], HoldPattern @ BaseDecode[ b64_String ] :> b64, None, Infinity ]
        }
    ],
    {
        <| "State" -> False, "Label" -> "FormattingToolUsed", "Name" -> "T" |>,
        True,
        True,
        RawBoxes
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-FormatToolCall-Large-Content-Compressed"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Custom FormatToolCall*)

(* A "FormatToolCall" processing function replaces the default formatting. Its result is converted to boxes, and the
   cell keeps the same style and tagging rules, so it serializes the same way: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData = <|
                "ChatNotebookSettings" -> <| "ProcessingFunctions" -> <| "FormatToolCall" -> (Framed[ #2[ "Name" ] ] &) |> |>
            |>
        },
        {
            NormalizeTextData @ FormatMarkdown[ "Text\n\n" <> tcWebFetcher[ "tc0301" ] <> "\n\nAfter" ],
            tcRoundTrip[ "Text\n\n" <> tcWebFetcher[ "tc0302" ] <> "\n\nAfter" ]
        }
    ],
    {
        {
            "Text\n",
            Cell[
                BoxData @ FrameBox[ "\"web_fetcher\"", ___ ],
                "InlineToolCall",
                OrderlessPatternSequence[
                    Background   -> None,
                    TaggingRules -> tags_ /; KeySort @ tags === KeySort @ <|
                        "Name"        -> "web_fetcher",
                        "DisplayName" -> "Web Fetcher",
                        "Label"       -> tcDefaultLabels[ "WebFetcher" ],
                        "ToolCall"    -> tcWebFetcher[ "tc0301" ],
                        "Parameters"  -> $tcWebFetcherQuery
                    |>
                ]
            ],
            "\nAfter"
        },
        "Text\n" <> tcWebFetcher[ "tc0302" ] <> "\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Custom-Formatter"
]

(* The processing function gets the tool call text and the full parsed tool call, including the icons and result
   that are not stored in the tagging rules. A Failure is passed the same way, and gives a "FailedToolCall" cell: *)
VerificationTest[
    Module[ { args, failedArgs, cells },
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData = <|
                    "ChatNotebookSettings" -> <| "ProcessingFunctions" -> <| "FormatToolCall" -> ((args = { ## }; "X") &) |> |>
                |>
            },
            cells = tcCells @ tcWebFetcher[ "tc0303" ]
        ];
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData = <|
                    "ChatNotebookSettings" -> <|
                        "ProcessingFunctions" -> <| "FormatToolCall" -> ((failedArgs = { ## }; "F") &) |>,
                        "ToolMethod"          -> "Simple"
                    |>
                |>
            },
            AppendTo[ cells, First @ tcCells[ "/zz\nfoo\n/exec\nRESULT\nx\nENDRESULT(tc0304)" ] ]
        ];
        { cells, args, failedArgs }
    ],
    {
        {
            Cell[ BoxData[ "\"X\"" ], "InlineToolCall", OrderlessPatternSequence[ Background -> None, TaggingRules -> _Association ] ],
            Cell[
                BoxData[ "\"F\"" ],
                "FailedToolCall",
                Background -> None
            ]
        },
        {
            tcWebFetcher[ "tc0303" ],
            KeyValuePattern @ {
                "Name"        -> "web_fetcher",
                "DisplayName" -> "Web Fetcher",
                "Icon"        -> _,
                "CallIcon"    -> _Function,
                "ToolCall"    -> tcWebFetcher[ "tc0303" ],
                "Parameters"  -> $tcWebFetcherQuery,
                "Result"      -> "ok"
            }
        },
        { "/zz\nfoo\n/exec\nRESULT\nx\nENDRESULT(tc0304)", Failure[ "InvalidToolCall", _ ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Custom-Formatter-Arguments"
]

(* A "FormatToolCall" processing function of None uses the default formatting: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData = <|
                "ChatNotebookSettings" -> <| "ProcessingFunctions" -> <| "FormatToolCall" -> None |> |>
            |>
        },
        tcLabel[ First @ tcCells @ tcWebFetcher[ "tc0305" ] ][[ { "State", "Label", "Name" } ]]
    ],
    <| "State" -> False, "Label" -> "FormattingToolLabelDoneWebFetcher", "Name" -> None |>,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Custom-Formatter-None"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Discarded Tool Calls*)

(* "/retry" discards the previous tool call and the text after it. In finished output, the discarded material is a
   closed gray opener labeled with the "FormattingDiscardedMaterial" string resource, followed by a line break: *)
VerificationTest[
    With[ { items = FormatMarkdown[ tcWebFetcher[ "tc0401" ] <> "\nBad.\n/retry\n" <> tcWebFetcher[ "tc0402" ] <> "\nDone." ] },
        {
            Replace[ NormalizeTextData @ items, Cell[ _, style_String, ___ ] :> style, { 1 } ],
            FirstCase[ items, Cell[ _, "DiscardedMaterial", opts___ ] :> { opts }, Missing[ ], Infinity ],
            tcOpenerState @ FirstCase[ items, Cell[ BoxData[ b_ ], "DiscardedMaterial", ___ ] :> b, Missing[ ], Infinity ],
            Union @ Cases[ items[[ 1 ]], FEPrivate`FrontEndResource[ "ChatbookStrings", s_String ] :> s, Infinity ],
            Union @ Cases[ items[[ 1 ]], FrontEnd`FileName[ { "Chatbook" }, file_String ] :> file, Infinity ],
            tcTags[ tcWebFetcher[ "tc0401" ] <> "\nBad.\n/retry\n" <> tcWebFetcher[ "tc0402" ] <> "\nDone." ][ "ToolCall" ]
        }
    ],
    {
        { "DiscardedMaterial", "\n", "InlineToolCall", "\nDone." },
        { Background -> None },
        False,
        { "FormattingDiscardedMaterial" },
        { "VerticalDividerDiscardedDefault.9.png", "VerticalDividerDiscardedHover.9.png", "VerticalDividerDiscardedPressed.9.png" },
        tcWebFetcher[ "tc0402" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Finished"
]

(* The discarded tool call and its text are formatted as usual (including markdown) and shown faded, one row per
   tool call. Line breaks within the discarded text are kept: *)
VerificationTest[
    {
        tcDiscardedContent @ FormatMarkdown[ tcWebFetcher[ "tc0403" ] <> "\nBad *one*.\n\nStill bad.\n/retry\nOK" ],
        tcDiscardedContent @ FormatMarkdown[ tcWebFetcher[ "tc0404" ] <> "\n/retry\nOK" ]
    },
    {
        Column[
            {
                RawBoxes @ Cell[
                    TextData @ {
                        Cell[ BoxData @ TemplateBox[ { __, KeyValuePattern[ "ToolCall" -> tcWebFetcher[ "tc0403" ] ] }, "ChatToolCall" ], "InlineToolCall", ___ ],
                        "\nBad ",
                        StyleBox[ "one", FontSlant -> Italic ],
                        ".\n\nStill bad."
                    },
                    "Text",
                    OrderlessPatternSequence[ Background -> None, FontOpacity -> 0.5 ]
                ]
            },
            Spacings -> 0.5
        ],
        Column[ { RawBoxes @ Cell[ TextData @ { Cell[ _, "InlineToolCall", ___ ] }, "Text", OrderlessPatternSequence[ Background -> None, FontOpacity -> 0.5 ] ] }, Spacings -> 0.5 ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Discarded-Content"
]

(* While streaming, the discarded material is a static placeholder without content: *)
VerificationTest[
    With[ { items = FormatMarkdown[ tcWebFetcher[ "tc0405" ] <> "\nBad.\n/retry\n" <> tcWebFetcher[ "tc0406" ] <> "\nDone.", "Streaming" ] },
        {
            Replace[ NormalizeTextData @ items, Cell[ _, style_String, ___ ] :> style, { 1 } ],
            tcOpenerState @ FirstCase[ items, Cell[ BoxData[ b_ ], "DiscardedMaterial", ___ ] :> b, Missing[ ], Infinity ],
            Union @ Cases[ items[[ 1 ]], FEPrivate`FrontEndResource[ "ChatbookStrings", s_String ] :> s, Infinity ],
            tcDiscardedContent @ items
        }
    ],
    {
        { "DiscardedMaterial", "\n", "InlineToolCall", "\nDone." },
        "Static",
        { "FormattingDiscardedMaterial" },
        Missing[ "NoContent" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Streaming"
]

(* Text before the discarded tool call is kept; everything from the tool call to "/retry" is discarded, including
   several paragraphs: *)
VerificationTest[
    tcStyles[ "Intro\n" <> tcWebFetcher[ "tc0407" ] <> "\nText A\n\nText B\n/retry\nFinal" ],
    { "Intro\n", "DiscardedMaterial", "\nFinal" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Text-Before-Kept"
]

(* Each "/retry" discards the tool call before it. Consecutive discarded tool calls are grouped into one opener, with
   one row per tool call, and while streaming into one placeholder: *)
VerificationTest[
    With[
        {
            md = StringJoin[
                tcWebFetcher[ #1 ], "\nBad one.\n/retry\n",
                tcWebFetcher[ #2 ], "\nBad two.\n/retry\n",
                tcWebFetcher[ #3 ], "\nDone."
            ] &
        },
        {
            tcStyles @ md[ "tc0425", "tc0426", "tc0427" ],
            tcStyles[ md[ "tc0428", "tc0429", "tc0430" ], "Streaming" ],
            Replace[
                tcDiscardedContent @ FormatMarkdown @ md[ "tc0431", "tc0432", "tc0433" ],
                cell: Cell[ _, "InlineToolCall", ___ ] :> Wolfram`Chatbook`Common`toolCallCellData[ cell ][ "ToolCall" ],
                Infinity
            ]
        }
    ],
    {
        { "DiscardedMaterial", "\n", "InlineToolCall", "\nDone." },
        { "DiscardedMaterial", "\n", "InlineToolCall", "\nDone." },
        Column[
            {
                RawBoxes @ Cell[ TextData @ { tcWebFetcher[ "tc0431" ], "\nBad one." }, "Text", ___ ],
                RawBoxes @ Cell[ TextData @ { tcWebFetcher[ "tc0432" ], "\nBad two." }, "Text", ___ ]
            },
            Spacings -> 0.5
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Grouped"
]

(* Failed tool calls can be discarded too, and get their own row: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        tcWithClickToCopy @ With[
            {
                md = StringJoin[
                    "/zz\nfoo\n/exec\nRESULT\nx\nENDRESULT(tc0434)\nBad.\n/retry\n",
                    "/wl\n1+1\n/exec\nRESULT\nerror\nENDRESULT(tc0435)\nWorse.\n/retry\nOK"
                ]
            },
            { tcStyles @ md, tcDiscardedContent @ FormatMarkdown @ md }
        ]
    ],
    {
        { "DiscardedMaterial", "\nOK" },
        Column[
            {
                RawBoxes @ Cell[
                    TextData @ {
                        Cell[
                            BoxData @ FrameBox[ InterpretationBox[ _, Failure[ "InvalidToolCall", _ ], ___ ], ___ ],
                            "FailedToolCall",
                            ___
                        ],
                        "\nBad."
                    },
                    "Text",
                    ___
                ],
                RawBoxes @ Cell[
                    TextData @ {
                        Cell[ BoxData @ TemplateBox[ { __, KeyValuePattern[ "ToolCall" -> "/wl\n1+1\n/exec\nRESULT\nerror\nENDRESULT(tc0435)" ] }, _ ], "InlineToolCall", ___ ],
                        "\nWorse."
                    },
                    "Text",
                    ___
                ]
            },
            Spacings -> 0.5
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Failed-ToolCall"
]

(* "/retry" at the end of the response: *)
VerificationTest[
    {
        tcStyles[ tcWebFetcher[ "tc0408" ] <> "\nBad.\n/retry" ],
        tcStyles[ tcWebFetcher[ "tc0409" ] <> "\nBad.\n/retry", "Streaming" ],
        tcStyles[ tcWebFetcher[ "tc0410" ] <> "\nBad.\n   /retry  \n" ]
    },
    { { "DiscardedMaterial" }, { "DiscardedMaterial" }, { "DiscardedMaterial" } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-At-End"
]

(* "/retry" before any tool call is removed: *)
VerificationTest[
    tcStyles[ "/retry\n" <> tcWebFetcher[ "tc0411" ] <> "\nDone." ],
    { "InlineToolCall", "\nDone." },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Without-ToolCall"
]

(* "/retry" must be followed by whitespace or the end of the response: *)
VerificationTest[
    tcStyles[ "Type /retrying to try again." ],
    { "Type /retrying to try again." },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Prefix-Not-Retry"
]

(* A "/retry" line is never the command of a simple tool call, even when an ENDRESULT follows: *)
VerificationTest[
    tcStyles[ tcWebFetcher[ "tc0421" ] <> "\nBad\n/retry\nfoo\nENDRESULT(tc0422)" ],
    { "DiscardedMaterial", "\nfoo\nENDRESULT(tc0422)" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Not-Simple-ToolCall"
]

(* Simple tool calls can be discarded too: *)
VerificationTest[
    tcStyles[ "/wl\n1\n/exec\nRESULT\n1\nENDRESULT(tc0412)\nBad.\n/retry\n/wl\n2\n/exec\nRESULT\n2\nENDRESULT(tc0413)\nOK" ],
    { "DiscardedMaterial", "\n", "InlineToolCall", "\nOK" },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Simple-ToolCalls"
]

(* Discarded material is not serialized (the line break after it is, so it leaves a blank line): *)
VerificationTest[
    tcRoundTrip[ "Intro\n" <> tcWebFetcher[ "tc0414" ] <> "\nBad.\n/retry\n" <> tcWebFetcher[ "tc0415" ] <> "\nDone." ],
    "Intro\n\n" <> tcWebFetcher[ "tc0415" ] <> "\nDone.",
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-RoundTrip"
]

(* With escaped markdown characters, discarded text has its escapes removed, and the streaming display is the same: *)
VerificationTest[
    {
        tcStyles[ tcWebFetcher[ "tc0416" ] <> "\nBad \\$5.\n/retry\n" <> tcWebFetcher[ "tc0417" ] <> "\nOK \\$5", "Streaming" ],
        tcOpenerState @ FirstCase[
            FormatMarkdown[ tcWebFetcher[ "tc0418" ] <> "\nBad \\$5.\n/retry\n" <> tcWebFetcher[ "tc0419" ] <> "\nOK \\$5", "Streaming" ],
            Cell[ BoxData[ b_ ], "DiscardedMaterial", ___ ] :> b,
            Missing[ ],
            Infinity
        ],
        tcDiscardedContent @ FormatMarkdown[ tcWebFetcher[ "tc0420" ] <> "\nBad \\$5.\n/retry\nOK" ]
    },
    {
        { "DiscardedMaterial", "\n", "InlineToolCall", "\nOK $5" },
        "Static",
        Column[ { RawBoxes @ Cell[ TextData @ { Cell[ _, "InlineToolCall", ___ ], "\nBad $5." }, ___ ] }, ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Retry-Escaped"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*End Markers in Tool Output*)

(* Text in a tool's output that looks like the end marker must not end the tool call (GH#314). appendToolResult puts a
   backslash in the literal marker "ENDRESULT". The formatter's end marker is case-sensitive, so other text such as
   "sendResult" is left alone. *)
VerificationTest[
    tcAppendResult[ method_String, output_String ] := Module[ { container, start },
        start = If[ method === "Simple",
                    "/wl\n1+1",
                    "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS"
                ];
        container = <| "FullContent" -> start, "DynamicContent" -> start |>;
        Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, <| "ToolMethod" -> method |>, output, "abc123xyz" ];
        container
    ];

    $tcMarkerOutputs = {
        "the marker ENDRESULT appears here",
        "before\nENDRESULT\nafter",
        "before\nENDRESULT(deadbeef)\nafter",
        "x = sendResult[ 1 ];",
        "before\nEndResult\nafter"
    };,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-Definitions-GH#314"
]

(* The whole result stays in the tool call box: *)
VerificationTest[
    tcStyles[ tcAppendResult[ "Textual", # ][ "FullContent" ] <> "Done." ] & /@ $tcMarkerOutputs,
    ConstantArray[ { "InlineToolCall", "\nDone." }, Length @ $tcMarkerOutputs ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-Textual-GH#314"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $tcSimpleMethod },
        tcStyles[ tcAppendResult[ "Simple", # ][ "FullContent" ] <> "Done." ] & /@ $tcMarkerOutputs
    ],
    ConstantArray[ { "InlineToolCall", "\nDone." }, Length @ $tcMarkerOutputs ],
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-Simple-GH#314"
]

(* The stored tool call text, and what parsePartialToolCallString shows for it when the tool result is no longer
   available (e.g. after restarting the kernel): *)
VerificationTest[
    With[
        {
            tool = tcTags[
                tcAppendResult[ "Textual", "before\nENDRESULT(deadbeef)\nsendResult[ 1 ]" ][ "FullContent" ] <> "Done."
            ][ "ToolCall" ]
        },
        { tool, Wolfram`Chatbook`Formatting`Private`parsePartialToolCallString[ tool ][ "Result" ] }
    ],
    {
        "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nbefore\nEND\\RESULT(deadbeef)\nsendResult[ 1 ]\nENDRESULT(abc123xyz)",
        "before\nEND\\RESULT(deadbeef)\nsendResult[ 1 ]"
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-ToolCallText-GH#314"
]

(* The marker is case-sensitive, so words that contain it in another case don't end a tool call, including in the
   arguments: *)
VerificationTest[
    {
        tcStyles[ "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"appendResult[ x ]\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nok\nENDRESULT(tc0701)\n\nDone." ],
        tcStyles[ "TOOLCALL: web_fetcher\n{\"url\":\"x\"}\nRESULT\nsee endresult here\nENDRESULT(tc0702)\n\nDone." ]
    },
    { { "InlineToolCall", "\nDone." }, { "InlineToolCall", "\nDone." } },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-Case-Sensitive-GH#314"
]

(* Both content strings are updated, and while streaming the split point is the real end marker: *)
VerificationTest[
    With[ { container = tcAppendResult[ "Textual", "before\nENDRESULT(deadbeef)\nafter" ] },
        {
            container[ "DynamicContent" ] === container[ "FullContent" ],
            StringEndsQ[
                First @ Wolfram`Chatbook`Common`streamingSplit[ container[ "DynamicContent" ] <> "Done now.", None ],
                "ENDRESULT(abc123xyz)"
            ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-EndMarker-DynamicContent-GH#314"
]

(* A result stays as the tool gave it. HTML entities, markdown escapes and the special tokens of a model are only changed in
   the text around it (a web page that has "&lt;b&gt;" shows how to write a tag): *)
VerificationTest[
    With[
        { text = "&lt;b&gt; &amp;amp; \\*\n&#69;NDRESULT\nEND<|image_sentinel|>RESULT\n&#10;ENDRESULTS" },
        { md = "&lt;1\n\n" <> tcAppendResult[ "Textual", text ][ "FullContent" ] <> "Done<|image_sentinel|> &lt;2." },
        {
            tcStyles @ md,
            tcStyles[ md, "Streaming" ],
            StringContainsQ[ tcTags[ md ][ "ToolCall" ], "\nRESULT\n" <> StringReplace[ text, "ENDRESULTS" -> "END\\RESULTS" ] <> "\nENDRESULT(abc123xyz)" ],
            tcInterpretedView[ First @ tcCells @ md ][ "Output" ][[ 1, 1 ]]
        }
    ],
    {
        { "<1\n", "InlineToolCall", "\nDone <2." },
        { "<1\n", "InlineToolCall", "\nDone <2." },
        True,
        { "&lt;b&gt; &amp;amp; \\*\n&#69;NDRESULT\nEND<|image_sentinel|>RESULT\n&#10;END\\RESULTS" }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCalls-Result-Text-Unchanged"
]

(* :!CodeAnalysis::EndBlock:: *)
