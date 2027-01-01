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
(*selectByCurrentValue*)
VerificationTest[
    UsingFrontEnd @ Module[ { notebooks, select },
        notebooks = CreateDocument[ { }, Visible -> False, TaggingRules -> <| "ChatNotebookSettings" -> # |> ] & /@ {
            <| |>,
            <| "WorkspaceChat" -> True, "AppName" -> "TestApp1" |>,
            <| "WorkspaceChat" -> False, "AppName" -> "TestApp2" |>,
            <| "WorkspaceChat" -> True, "AppName" -> "TestApp2" |>
        };

        select[ key_, test___ ] := Flatten @ Position[
            notebooks,
            Alternatives @@ Wolfram`Chatbook`Common`selectByCurrentValue[
                notebooks,
                { TaggingRules, "ChatNotebookSettings", key },
                test
            ]
        ];

        WithCleanup[
            {
                select[ "WorkspaceChat" ],
                select[ "AppName", SameAs[ "TestApp2" ] ],
                select[ "AppName", SameAs[ "TestApp3" ] ],
                Wolfram`Chatbook`Common`selectByCurrentValue[ { }, Magnification ],
                (* Used to find the window of an app with its own chats: *)
                Wolfram`Chatbook`ChatModes`Common`findCurrentWorkspaceChat[ "TestApp2" ] === Last @ notebooks
            },
            NotebookClose /@ notebooks
        ]
    ],
    { { 2, 4 }, { 3, 4 }, { }, { }, True },
    TestID -> "SelectByCurrentValue"
]

(* :!CodeAnalysis::EndBlock:: *)
