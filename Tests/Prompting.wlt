(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Placeholders*)

(* The "Placeholders" component is pulled in automatically wherever Wolfram Language style guidelines apply: *)
VerificationTest[
    Wolfram`Chatbook`Common`withBasePromptBuilder[
        Wolfram`Chatbook`Common`needsBasePrompt[ "WolframLanguageStyle" ];
        Wolfram`Chatbook`Common`$basePrompt
    ],
    _String? (StringContainsQ[ #, "Placeholder[\"description\"]" ] &),
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-Placeholders-WolframLanguageStyle"
]

VerificationTest[
    Wolfram`Chatbook`Common`withBasePromptBuilder[
        Wolfram`Chatbook`Common`needsBasePrompt[ "WolframLanguage" ];
        Wolfram`Chatbook`Common`$basePrompt
    ],
    _String? (StringContainsQ[ #, "Placeholder[\"description\"]" ] &),
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-Placeholders-WolframLanguageClass"
]

(* It should not appear when no Wolfram Language prompting was requested: *)
VerificationTest[
    Wolfram`Chatbook`Common`withBasePromptBuilder @ Wolfram`Chatbook`Common`$basePrompt,
    _String? (StringFreeQ[ #, "Placeholder" ] &),
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-Placeholders-NotIncludedByDefault"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Packages*)

(* The style guidelines ask for existing functions, so they come with the rule against guessing the names of packages: *)
VerificationTest[
    BasePrompt[ "WolframLanguageStyle" ],
    _String? (StringContainsQ[ #, "Never guess their names" ] &),
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-Packages-WolframLanguageStyle"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Code Folding*)
VerificationTest[
    (* The system prompt of a chat that has the Wolfram Language style guidelines: *)
    styleGuidelines[ settings_Association ] := Wolfram`Chatbook`Common`withChatState @ Module[ { resolved },
        resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
            Wolfram`Chatbook`Common`$defaultChatSettings,
            <|
                "LLMEvaluator"     -> "CodeAssistant",
                "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                "PromptGenerators" -> { },
                settings
            |>
        };
        Block[ { $CurrentChatSettings = resolved },
            First[ Wolfram`Chatbook`Common`constructMessages[ resolved, { Cell[ "Hello", "ChatInput" ] } ] ][ "Content" ]
        ]
    ];

    (* Whether the prompt has the style guidelines, and whether these include the instructions for folding code: *)
    codeFoldingQ[ prompt_String ] := {
        StringContainsQ[ prompt, "Wolfram Language Style Guidelines" ],
        StringContainsQ[ prompt, "<Iconize" ]
    };
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CodeFolding-Definitions"
]

(* The instructions for folding code are part of the Wolfram Language style guidelines: *)
VerificationTest[
    codeFoldingQ @ styleGuidelines @ <| |>,
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CodeFolding-Included"
]

(* Folded code needs the formatting of a notebook to be displayed as intended, so it's left out otherwise: *)
VerificationTest[
    codeFoldingQ @ styleGuidelines @ <| "AutoFormat" -> False |>,
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CodeFolding-AutoFormat"
]

VerificationTest[
    codeFoldingQ @ GenerateLLMConfiguration[ "CodeAssistant" ][ "Prompts" ][[ 1 ]],
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CodeFolding-GenerateLLMConfiguration"
]

(* AgentEvaluate gives its result as a string: *)
VerificationTest[
    Module[ { sent, submit },
        submit[ messages_, _, opts___ ] :=
            With[ { handlers = Lookup[ { opts }, HandlerFunctions ] },
                sent = messages;
                handlers[ "BodyChunkReceived" ][ <|
                    "BodyChunk"          -> "data: {}\n\n",
                    "BodyChunkProcessed" -> { <| "CallID" -> "msg", "ContentChunk" -> "Hi", "Type" -> "Text" |> }
                |> ];
                handlers[ "TaskFinished" ][ <|
                    "TaskStatus" -> "Finished",
                    "EventName"  -> "TaskFinished",
                    "StatusCode" -> 200
                |> ];
                None
            ];
        {
            AgentEvaluate[
                "Hello",
                <|
                    "BasePrompt"          -> { "WolframLanguageStyle" },
                    "LLMEvaluator"        -> "PlainChat",
                    "Model"               -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                    "ProcessingFunctions" -> <| "ChatSubmit" -> submit |>,
                    "ToolsEnabled"        -> False
                |>
            ],
            codeFoldingQ @ First[ sent ][ "Content" ]
        }
    ],
    { "Hi", { True, False } },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CodeFolding-AgentEvaluate"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Components Enabled for a Model*)

(* A component that is disabled by default stays enabled for the rest of the session once settings that enable it are
   resolved in a chat state that is not scoped, which some tests do. So the tests of these components start with them
   disabled: *)
withDisabledBasePrompts // Attributes = { HoldFirst };
withDisabledBasePrompts[ eval_ ] := Block[
    {
        Wolfram`Chatbook`Common`$disabledBasePrompts = Union[
            Wolfram`Chatbook`Common`$disabledBasePrompts,
            {
                "FunctionRepositoryIntegration",
                "FunctionRepositoryPreference",
                "ReasonableAssumptions",
                "WolframLanguageEvaluatorToolCode"
            }
        ]
    },
    eval
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluator Tool Code*)

(* gpt-6.1-sol tends to only show the result of code it evaluated, so it's told to include the code. This is only
   enabled for the "GPT6Plus" family: *)
VerificationTest[
    withDisabledBasePrompts[
        StringContainsQ[
            styleGuidelines @ <| "Model" -> <| "Service" -> "OpenAI", "Name" -> #1 |> |>,
            "also give the code that produced it in a code block"
        ] & /@ { "gpt-6.1-sol", "gpt-6.2-sol", "gpt-6.1-terra", "gpt-5.4", "gpt-4o" }
    ],
    { True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-EvaluatorToolCode"
]

(* Exported configurations are not used in a chat with collapsed tool calls: *)
VerificationTest[
    StringContainsQ[
        GenerateLLMConfiguration[
            "CodeAssistant",
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-6.1-sol" |> |>
        ][ "Prompts" ][[ 1 ]],
        "also give the code that produced it in a code block"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-EvaluatorToolCode-GenerateLLMConfiguration"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluator Tool Verify*)

(* Models sometimes give code with functions or options that don't exist, so a chat that has the evaluator tool is asked
   to verify code before giving it to the user. A chat without the evaluator tool is not: *)
VerificationTest[
    StringContainsQ[ styleGuidelines @ #, "to verify code works as expected before giving it to the user" ] & /@ {
        <| |>,
        <| "ToolSelectionType" -> <| "WolframLanguageEvaluator" -> None |> |>,
        <| "ToolsEnabled" -> False |>
    },
    { True, False, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-EvaluatorToolVerify"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reasonable Assumptions*)

(* Asked for something that leaves a detail open ("Compute the weight of a dinosaur"), gpt-6.1-sol only asks which one is
   meant, so it's told to pick a reasonable one and answer. This is a general instruction that is only enabled for the
   "GPT6Plus" family: *)
VerificationTest[
    withDisabledBasePrompts[
        StringContainsQ[
            styleGuidelines @ <| "Model" -> <| "Service" -> "OpenAI", "Name" -> #1 |> |>,
            "Only ask first when there is nothing reasonable to assume"
        ] & /@ { "gpt-6.1-sol", "gpt-6.2-sol", "gpt-6.1-terra", "gpt-5.4", "gpt-4o" }
    ],
    { True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ReasonableAssumptions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Function Repository Preference*)

(* When documentation for resource functions is found, gpt-6.1-sol is also told to use a function that does what the
   user asks for, since it otherwise works out the answer itself: *)
VerificationTest[
    withDisabledBasePrompts[
        Function[ name,
            Wolfram`Chatbook`Common`withChatState[
                Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
                    Wolfram`Chatbook`Common`$defaultChatSettings,
                    <| "Model" -> <| "Service" -> "OpenAI", "Name" -> name |>, "PromptGenerators" -> { } |>
                };
                Wolfram`Chatbook`Common`withBasePromptBuilder[
                    Wolfram`Chatbook`Common`needsBasePrompt[ "FunctionRepositoryIntegration" ];
                    {
                        StringContainsQ[ Wolfram`Chatbook`Common`$basePrompt, "first-class citizens" ],
                        StringContainsQ[
                            Wolfram`Chatbook`Common`$basePrompt,
                            "instead of working out the answer another way"
                        ]
                    }
                ]
            ]
        ] /@ { "gpt-6.1-sol", "gpt-6.2-sol", "gpt-5.4", "gpt-4o" }
    ],
    { { True, True }, { True, True }, { True, False }, { False, False } },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-FunctionRepositoryPreference"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cell Syntax*)

(* A chat that has the notebook tools gets notebooks in the cell syntax (docs/cell-syntax.md). It is told what it needs
   to read cells and to name them, that it gets the user's notebooks this way, and that a change that the user asks for
   is made with the tools without asking first, since the user reviews it. Every request of such a chat carries the text,
   so it stays short (858 characters when this test was last changed). Image links are explained by "ExpressionURIs". *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$WorkspaceChat        = True,
            Wolfram`Chatbook`Common`$selectedTools = KeyTake[ Wolfram`Chatbook`$DefaultTools, { "ReadCells" } ]
        },
        With[ { text = Wolfram`Chatbook`Common`$basePromptComponents[ "CellSyntax" ] },
            {
                StringContainsQ[ text, # ] & /@ {
                    "<cell id='c3' style='Input'>", "The id names the cell in the notebook tools", "Markdown",
                    "Wolfram Language", "Do not escape code with HTML entities",
                    "<RawBoxes>...</RawBoxes>", "copy it unchanged, with its tags", "<Iconize label=",
                    "Output cells", "truncated='true'", "NEVER write these tags in replies to the user",
                    "without asking first: the user reviews the edits and accepts or rejects them"
                },
                StringLength @ text <= 860,
                StringContainsQ[ BasePrompt[ "CellSyntax" ], text ],
                StringCases[ BasePrompt[ "NotebooksPreamble" ], "you will see it " ~~ format: Except[ "." ].. ~~ "." :> format ]
            }
        ]
    ],
    { { True.. }, True, True, { "as cells in tags (see below)" } },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CellSyntax"
]

(* Other chats get neither: their base prompt is what it was, and the text does not count against their token budget *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$WorkspaceChat        = True,
            Wolfram`Chatbook`Common`$selectedTools = KeyTake[ Wolfram`Chatbook`$DefaultTools, { "NotebookReader" } ]
        },
        {
            Wolfram`Chatbook`Common`$basePromptComponents[ "CellSyntax" ],
            StringFreeQ[ BasePrompt[ { "Notebooks", "CellSyntax" } ], "<cell" | "RawBoxes" ],
            StringCases[ BasePrompt[ "NotebooksPreamble" ], "you will see it " ~~ format: Except[ "." ].. ~~ "." :> format ],
            StringFreeQ[ Wolfram`Chatbook`Common`$fullBasePrompt, "<cell" | "RawBoxes" ]
        }
    ],
    { "", True, { "formatted as markdown" }, True },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-CellSyntax-OtherChats"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Expression URIs*)

(* One component tells the model what image links and <!uri!> stand for and how to use them. It replaced ten older
   components, which are no longer base prompt names: *)
VerificationTest[
    With[ { prompt = BasePrompt[ "ExpressionURIs" ] },
        {
            StringContainsQ[ prompt, # ] & /@ {
                "appear as links like ![label](attachment://content-id), and in Wolfram Language code as \
<!attachment://content-id!>. Both stand for the thing itself.",
                "\n\t* in your response, write ![label](attachment://content-id) to show it to the user\n",
                "\n\t* in Wolfram Language code (evaluator inputs and code blocks), write <!attachment://content-id!> \
as an expression: ``ColorNegate[<!attachment://content-id!>]``\n",
                "To show or use the thing, always do it like this. \
Don't recreate it, and don't try to write out the thing as text.",
                "doesn't know about this notation, so don't talk about it."
            },
            Intersection[
                BasePrompt[ ],
                {
                    "AudioBoxImporting", "ExpressionURIResults", "MarkdownImageBox", "MarkdownImageBoxImporting",
                    "SpecialURI", "SpecialURIAudio", "SpecialURIDynamic", "SpecialURIImporting", "SpecialURIs",
                    "SpecialURIVideo", "VideoBoxImporting"
                }
            ],
            MemberQ[ BasePrompt[ ], "ExpressionURIs" ]
        }
    ],
    { { True.. }, { }, True },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ExpressionURIs"
]

(* A chat gets the component with its first expression URI, which every producer makes with MakeExpressionURI, with an
   image of a formatted response in the history, which is serialized as its image link, and with a tool call in the
   history whose result has a link. A web image in a formatted response is not an expression URI: *)
VerificationTest[
    Module[ { collects, imageCell, toolCallCell },
        collects[ eval_ ] := Wolfram`Chatbook`Common`withBasePromptBuilder[
            eval;
            MemberQ[ Wolfram`Chatbook`Common`collectedBasePromptNames[ ], "ExpressionURIs" ]
        ];
        SetAttributes[ collects, HoldFirst ];
        imageCell = Cell[
            TextData @ {
                "Here: ",
                Cell @ BoxData @ TagBox[
                    "image",
                    "MarkdownImage",
                    AutoDelete   -> True,
                    TaggingRules -> <| "CellToStringData" -> # |>
                ]
            },
            "Text"
        ] &;
        toolCallCell = Cell[
            TextData @ {
                Cell[ "tool", "InlineToolCall", TaggingRules -> <| "ToolCall" -> # |> ],
                "\nHere it is."
            },
            "ChatOutput"
        ] &;
        {
            collects @ Null,
            collects @ MakeExpressionURI @ Graphics @ Disk[ ],
            collects @ CellToString @ imageCell[ "![My plot](attachment://content-abcde)" ],
            CellToString @ imageCell[ "![My plot](attachment://content-abcde)" ],
            collects @ CellToString @ imageCell[ "![A cat](https://example.com/cat.png)" ],
            collects @ CellToString @ toolCallCell[ "read_cells\n<cell>![Image](attachment://content-abcde)</cell>" ],
            collects @ CellToString @ toolCallCell[ "evaluator\nOut[1]= 2" ]
        }
    ],
    { False, True, True, "Here: ![My plot](attachment://content-abcde)", False, True, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ExpressionURIs-Triggers"
]

(* :!CodeAnalysis::EndBlock:: *)
