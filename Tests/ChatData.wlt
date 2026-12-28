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

(* Evaluates eval with no stored chat data, room for three records, and the front end replaced by stubs. `cell[ rules ]`
   is an output cell with the given tagging rules, and a message for the user ends the evaluation: *)
VerificationTest[
    SetAttributes[ withChatData, HoldFirst ];
    withChatData[ eval_ ] := Block[
        {
            Wolfram`Chatbook`ChatData`Private`$chatDataRecords    = <| |>,
            Wolfram`Chatbook`ChatData`Private`$maxChatDataRecords = 3,
            Wolfram`Chatbook`Common`throwMessageDialog            = Function[ Throw[ { "Dialog", # }, withChatData ] ],
            CurrentValue                                          = currentTaggingRule
        },
        Catch[ eval, withChatData ]
    ];
    cell[ rules_ ] := CellObject[ "test", rules ];
    currentTaggingRule[ CellObject[ _, rules_ ], { TaggingRules, key_ } ] := Lookup[ rules, key, Inherited ];
    storedCell[ data_ ] := cell @ <| "ChatDataID" -> Wolfram`Chatbook`Common`storeChatData @ data |>;
    legacyCell[ data_ ] := cell @ <| "ChatData" -> BaseEncode @ BinarySerialize @ data |>;
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Stored Chat Data*)
VerificationTest[
    withChatData @ With[ { output = storedCell @ <| "Data" -> 1 |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Wolfram`Chatbook`Common`getChatData @ output }
    ],
    { True, <| "Data" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Stored-GH#2138"
]

(* The least recently used data is dropped when there's no more room: *)
VerificationTest[
    withChatData @ Module[ { outputs },
        outputs = Table[ storedCell @ <| "Data" -> i |>, { i, 3 } ];
        Wolfram`Chatbook`Common`getChatData @ First @ outputs;
        AppendTo[ outputs, storedCell @ <| "Data" -> 4 |> ];
        Wolfram`Chatbook`Common`chatDataQ /@ outputs
    ],
    { True, False, True, True },
    SameTest -> MatchQ,
    TestID   -> "Least-Recently-Used-Dropped-GH#2138"
]

(* The data isn't available after a kernel restart: *)
VerificationTest[
    withChatData @ With[ { output = cell @ <| "ChatDataID" -> "from-an-earlier-session" |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Catch[ Wolfram`Chatbook`Common`getChatData @ output, withChatData ] }
    ],
    { False, { "Dialog", "ChatObjectNotAvailable" } },
    SameTest -> MatchQ,
    TestID   -> "No-Longer-Available-GH#2138"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Other Cells*)

(* Cells written by earlier versions have the data itself: *)
VerificationTest[
    withChatData @ With[ { output = legacyCell @ <| "Data" -> 1 |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Wolfram`Chatbook`Common`getChatData @ output }
    ],
    { True, <| "Data" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Written-By-Earlier-Version-GH#2138"
]

(* Cells that were restored from the chat history never have data: *)
VerificationTest[
    withChatData @ With[ { output = cell @ <| |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Catch[ Wolfram`Chatbook`Common`getChatData @ output, withChatData ] }
    ],
    { False, { "Dialog", "ChatObjectNotAvailable" } },
    SameTest -> MatchQ,
    TestID   -> "No-Chat-Data"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Output Menu*)

(* "Copy ChatObject" is only in the menu of outputs that have chat data: *)
VerificationTest[
    withChatData @ Block[
        {
            Wolfram`Chatbook`Common`parentCell = Identity,
            AttachCell = Function[ First @ Cases[ #2, TemplateBox[ _, name_ ] :> name, { 0, Infinity } ] ]
        },
        Wolfram`Chatbook`Actions`Private`openChatOutputMenu /@ {
            storedCell @ <| "Data" -> 1 |>,
            cell @ <| "ChatDataID" -> "from-an-earlier-session" |>
        }
    ],
    { "ChatOutputMenu", "ChatOutputMenuNoChatObject" },
    SameTest -> MatchQ,
    TestID   -> "Output-Menu-GH#2138"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Pages*)

(* Writes an output cell with the given tagging rules, and evaluates its chat input again: the active cell takes the place
   of the first one, and gets the tagging rules of a finished answer. Gives the output cell, which shows its second page: *)
VerificationTest[
    answerRules[ answer_String, pageData_ ] := Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
        <| "Data" -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |> |>,
        answer,
        Inherited,
        TextData @ { answer },
        pageData
    ];
    writeAnswer[ answer_String, rules_ ] := (
        SelectionMove[ $TestNotebook, After, Notebook ];
        NotebookWrite[ $TestNotebook, Cell[ TextData @ { answer }, "ChatOutput", TaggingRules -> rules ] ];
        Last @ Cells[ $TestNotebook, CellStyle -> "ChatOutput" ]
    );
    createPagedOutput[ firstRules_ ] := Module[ { first, output },
        first  = writeAnswer[ "First answer", firstRules ];
        output = Block[
            { Wolfram`Chatbook`Common`cellPrint = (NotebookDelete @ first; writeAnswer[ "Second answer", <| |> ]) & },
            Wolfram`Chatbook`SendChat`Private`prepareChatOutputPage[ first, Cell[ "", "ChatOutput" ] ]
        ];
        CurrentValue[ output, TaggingRules ] =
            answerRules[ "Second answer", CurrentValue[ output, { TaggingRules, "PageData" } ] ];
        output
    ];
    (* The text that's shown, and the answer in the data for "Copy ChatObject" and feedback: *)
    shownAndCopied[ output_ ] := {
        First @ Cases[ NotebookRead @ output, _String? (StringEndsQ[ " answer" ]), { 0, Infinity } ],
        If[ Wolfram`Chatbook`Common`chatDataQ @ output,
            Wolfram`Chatbook`Common`getChatData[ output ][[ "Data", "Messages", -1, "Content" ]],
            None
        ]
    };
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Page-Definitions"
]

(* "Copy ChatObject" and feedback use the answer that's shown: *)
VerificationTest[
    WithTestNotebook[ Module[ { output },
        output = createPagedOutput @ answerRules[ "First answer", Inherited ];
        {
            shownAndCopied @ output,
            Wolfram`Chatbook`Actions`Private`TabLeft @ output; shownAndCopied @ output,
            Wolfram`Chatbook`Actions`Private`TabRight @ output; shownAndCopied @ output
        }
    ], { } ],
    {
        { "Second answer", "Second answer" },
        { "First answer" , "First answer"  },
        { "Second answer", "Second answer" }
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Data-Of-Shown-Page-GH#2156"
]

(* An answer without an ID (e.g. of an earlier version) has no data, instead of the data of the newest answer: *)
VerificationTest[
    WithTestNotebook[ Module[ { output },
        output = createPagedOutput @ <| |>;
        {
            Wolfram`Chatbook`Actions`Private`TabLeft @ output; shownAndCopied @ output,
            Wolfram`Chatbook`Actions`Private`TabRight @ output; shownAndCopied @ output
        }
    ], { } ],
    { { "First answer", None }, { "Second answer", "Second answer" } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Page-Without-Data-GH#2156"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Feedback Buttons*)

(* The feedback buttons' check has to be a displayed Dynamic. As the selector of a PaneSelector, its TrackedSymbols would be
   ignored, so it would run again after every Chatbook call, and the checks of two outputs would trigger each other
   endlessly: *)
VerificationTest[
    Count[
        Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
        DynamicBox[ check_ /; ! FreeQ[ Unevaluated @ check, "ChatDataQ" ], ___, TrackedSymbols :> { }, ___ ],
        Infinity
    ],
    1,
    SameTest -> MatchQ,
    TestID   -> "Feedback-Buttons-Check-Once-GH#2138"
]

(* :!CodeAnalysis::EndBlock:: *)
