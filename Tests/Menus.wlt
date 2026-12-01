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

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* Evaluates the check mark Dynamic of a menu item in the Notebook Properties sidebar (AI Settings), with the
       notebook's own "Model" value (raw) and the resolved CurrentChatSettings value (resolved) in place of the two
       settings reads. Gives "Shown" or "Hidden": *)
    sidebarMenuCheckmark[ category_, value_, raw_, resolved_ ] := Replace[
        ReleaseHold[
            FirstCase[
                Wolfram`Chatbook`Menus`Private`sidebarMenuItemIcon[
                    <| "Category" -> category, "Value" -> value, "Icon" -> None |>,
                    NotebookObject[ "sidebar-test-notebook", "sidebar-test-notebook" ]
                ],
                Dynamic[ e_, ___ ] :> HoldComplete @ e,
                HoldComplete @ Missing[ "NoDynamic" ],
                { 0, Infinity }
            ] /. {
                HoldPattern @ CurrentValue[ _, { TaggingRules, "ChatNotebookSettings", "Model" } ] :> raw,
                HoldPattern @ Wolfram`Chatbook`CurrentChatSettings[ _, "Model" ] :> resolved
            }
        ],
        {
            Style[ "\[Checkmark]", FontColor -> _ ] -> "Shown",
            Style[ "\[Checkmark]", ShowContents -> False ] -> "Hidden"
        }
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Sidebar Model Check Marks*)
VerificationTest[
    {
        sidebarMenuCheckmark[ "Service", "OpenAI"   , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "LLMKit"   , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "OpenAI"   , Inherited            , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "OpenAI"   , { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ],
        sidebarMenuCheckmark[ "Service", "Anthropic", { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ]
    },
    { "Shown", "Hidden", "Shown", "Shown", "Hidden" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-Service-StringModel-GH#1840"
]

VerificationTest[
    {
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4o", "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , Inherited            , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ]
    },
    { "Shown", "Hidden", "Shown", "Shown" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-ModelName-StringModel-GH#1840"
]

(* These forms already worked. The "Automatic" item of a service with no model list has "Value" -> None, so it's checked
   for a model with a "Service" but no "Name": *)
VerificationTest[
    With[
        {
            llmKit = <| "Service" -> "LLMKit", "Name" -> Automatic |>,
            openAI = <| "Service" -> "OpenAI", "Name" -> "gpt-4" |>,
            ollama = <| "Service" -> "Ollama" |>,
            rules  = { "Service" -> "OpenAI", "Name" -> "gpt-4" }
        },
        {
            sidebarMenuCheckmark[ "Service"  , "LLMKit", llmKit   , llmKit ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", llmKit   , llmKit ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", Inherited, openAI ],
            sidebarMenuCheckmark[ "ModelName", "gpt-4" , Inherited, openAI ],
            sidebarMenuCheckmark[ "ModelName", None    , ollama   , ollama ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", rules    , rules  ],
            sidebarMenuCheckmark[ "ModelName", "gpt-4" , rules    , rules  ]
        }
    ],
    { "Shown", "Hidden", "Shown", "Shown", "Shown", "Shown", "Shown" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-AssociationModel"
]

(* An explicit "Model" -> Automatic means $DefaultModel (GH#1838). The "Automatic" item with "Value" -> None must not be
   checked for this, or for a value that isn't a model: *)
VerificationTest[
    Block[ { $DefaultModel = <| "Service" -> "Anthropic", "Name" -> "claude-test" |> },
        {
            sidebarMenuCheckmark[ "Service"  , "Anthropic"  , Automatic, Automatic ],
            sidebarMenuCheckmark[ "Service"  , "LLMKit"     , Automatic, Automatic ],
            sidebarMenuCheckmark[ "ModelName", "claude-test", Automatic, Automatic ],
            sidebarMenuCheckmark[ "ModelName", None         , Automatic, Automatic ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI"     , 123      , 123       ],
            sidebarMenuCheckmark[ "ModelName", None         , 123      , 123       ]
        }
    ],
    { "Shown", "Hidden", "Shown", "Hidden", "Hidden", "Hidden" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-OtherModelValues-GH#1840"
]

(* :!CodeAnalysis::EndBlock:: *)
