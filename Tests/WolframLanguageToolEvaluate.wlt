(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName[ $TestFileName ], "Common.wl" } ],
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

VerificationTest[
    Context @ WolframLanguageToolEvaluate,
    "Wolfram`Chatbook`",
    SameTest -> MatchQ,
    TestID   -> "WolframLanguageToolEvaluateContext"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*WolframLanguageToolEvaluate*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Basic Evaluation*)
VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", Method -> "Session" ],
    _String? (StringMatchQ[ "Out["~~DigitCharacter..~~"]= 2"]),
    SameTest -> MatchQ,
    TestID   -> "BasicEvaluation"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", "String", Method -> "Session" ],
    _String? (StringMatchQ[ "Out["~~DigitCharacter..~~"]= 2"]),
    SameTest -> MatchQ,
    TestID   -> "StringProperty"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Session" ],
    HoldCompleteForm[ 2 ],
    SameTest -> MatchQ,
    TestID   -> "ResultProperty"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", { "Result", "String" }, Method -> "Session" ],
    KeyValuePattern @ { "Result" -> HoldCompleteForm[ 2 ], "String" -> _String },
    SameTest -> MatchQ,
    TestID   -> "MultipleProperties"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", All, Method -> "Session" ],
    KeyValuePattern @ { "Result" -> HoldCompleteForm[ 2 ], "String" -> _String },
    SameTest -> MatchQ,
    TestID   -> "AllProperties"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Natural Language Input*)
VerificationTest[
    string = WolframLanguageToolEvaluate[ "\[FreeformPrompt][\"Boston, MA\"]", Method -> "Session" ],
    _String,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-1"
]

VerificationTest[
    StringContainsQ[
        string,
        "[INFO] Interpreted \"Boston, MA\" as: Entity[\"City\", {\"Boston\", \"Massachusetts\", \"UnitedStates\"}]"
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-1-InfoMessage"
]

VerificationTest[
    StringEndsQ[
        string,
        "Out[" ~~ DigitCharacter.. ~~ "]= Entity[\"City\", {\"Boston\", \"Massachusetts\", \"UnitedStates\"}]"
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-1-Output"
]

VerificationTest[
    string = WolframLanguageToolEvaluate[ "\[FreeformPrompt][\"Springfield\"]", Method -> "Session" ],
    _String,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-2"
]

VerificationTest[
    StringContainsQ[
        string,
        "[WARNING] Interpreted \"Springfield\" as " ~~ __ ~~ " with other possible interpretations:"
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-2-WarningMessage"
]

VerificationTest[
    StringContainsQ[ string, "Entity[\"City\", {\"Springfield\", \"Illinois\", \"UnitedStates\"}]" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-2-Result"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*List Input*)
(* A list of queries is interpreted element-wise, splicing a list of interpretations into the surrounding code. *)
VerificationTest[
    as = WolframLanguageToolEvaluate[
        "\[FreeformPrompt][{\"Boston, MA\", \"Chicago, IL\"}]",
        All,
        Method -> "Session"
    ],
    KeyValuePattern @ {
        "Result" -> HoldCompleteForm @ {
            Entity[ "City", { "Boston", "Massachusetts", "UnitedStates" } ],
            Entity[ "City", { "Chicago", "Illinois", "UnitedStates" } ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List"
]

VerificationTest[
    StringContainsQ[
        as[ "String" ],
        "[INFO] Interpreted \"Boston, MA\" as: Entity[\"City\", {\"Boston\", \"Massachusetts\", \"UnitedStates\"}]"
    ] && StringContainsQ[
        as[ "String" ],
        "[INFO] Interpreted \"Chicago, IL\" as: Entity[\"City\", {\"Chicago\", \"Illinois\", \"UnitedStates\"}]"
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-InfoMessages"
]

(* A single-element list interprets to a list, not a bare interpretation. *)
VerificationTest[
    WolframLanguageToolEvaluate[ "\[FreeformPrompt][{\"Boston, MA\"}]", "Result", Method -> "Session" ],
    HoldCompleteForm @ { Entity[ "City", { "Boston", "Massachusetts", "UnitedStates" } ] },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-SingleElement"
]

(* An empty list has nothing to interpret, so it evaluates to itself. The unquoted-query auto-correct used to
   rewrite it into the query "{}", which reached the right answer only because the interpreter happened to read
   "{}" back as an empty list. *)
VerificationTest[
    as = WolframLanguageToolEvaluate[ "\[FreeformPrompt][{}]", All, Method -> "Session" ],
    KeyValuePattern @ { "Result" -> HoldCompleteForm @ { } },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-Empty"
]

VerificationTest[
    StringFreeQ[ as[ "String" ], "Interpreted" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-Empty-NotInterpreted"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "\[FreeformPrompt][{ }]", "Result", Method -> "Session" ],
    HoldCompleteForm @ { },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-Empty-Whitespace"
]

(* The optional type specifier constrains every element of the list. *)
VerificationTest[
    WolframLanguageToolEvaluate[ "\[FreeformPrompt][{\"France\", \"Germany\"}, Entity]", "Result", Method -> "Session" ],
    HoldCompleteForm @ { Entity[ "Country", "France" ], Entity[ "Country", "Germany" ] },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-TypeSpecifier"
]

VerificationTest[
    WolframLanguageToolEvaluate[
        "EntityValue[\[FreeformPrompt][{\"France\", \"Germany\"}, Entity], \"Population\"]",
        "Result",
        Method -> "Session"
    ],
    HoldCompleteForm @ { _Quantity, _Quantity },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-InExpression"
]

(* An element that cannot be interpreted fails on its own without discarding the others. *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "\[FreeformPrompt][{\"France\", \"three point one four\"}, Entity]",
        "Result",
        Method -> "Session"
    ],
    HoldCompleteForm @ { Entity[ "Country", "France" ], $Failed },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-PartialFailure"
]

(* A list that is not made up entirely of strings is still rejected as invalid arguments. *)
VerificationTest[
    as = WolframLanguageToolEvaluate[ "\[FreeformPrompt][{\"France\", 5}]", All, Method -> "Session" ],
    KeyValuePattern @ { "Result" -> HoldCompleteForm @ $Failed },
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-InvalidElement"
]

VerificationTest[
    StringContainsQ[ as[ "String" ], "[ERROR] invalid arguments in" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "NaturalLanguageInput-List-InvalidElement-Message"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Multimodal Input*)
VerificationTest[
    WolframLanguageToolEvaluate[ { "ImageDimensions[", RandomImage[ ], "]" }, "Result", Method -> "Session" ],
    HoldCompleteForm @ { _Integer, _Integer },
    SameTest -> MatchQ,
    TestID   -> "MultimodalInput-1"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Auto-Correcting Input*)
VerificationTest[
    WolframLanguageToolEvaluate[ "Dimensions[{{1,2},{3,4},{5,6}}", "Result", Method -> "Session" ],
    HoldCompleteForm @ { 3, 2 },
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-1"
]

VerificationTest[
    WolframLanguageToolEvaluate[ { "ImageDimensions[", RandomImage[ ] }, "Result", Method -> "Session" ],
    HoldCompleteForm @ { _Integer, _Integer },
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-2"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Edge Cases*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Empty Sequence*)
VerificationTest[
    WolframLanguageToolEvaluate[ "Sequence[]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "Out[1]= Sequence[]",
        "Result" -> HoldCompleteForm @ Sequence[ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-SequenceInput"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Sneaky Throw*)
VerificationTest[
    as = WolframLanguageToolEvaluate[ "Throw[Unevaluated[Throw[Null]]]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> _String,
        "Result" -> HoldCompleteForm @ Hold @ Throw @ Null
    },
    { Throw::nocatch },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtThrow"
]

VerificationTest[
    StringContainsQ[ as[ "String" ], "Throw::nocatch: Uncaught Throw[Null] returned to top level." ],
    True,
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtThrow-Message"
]

VerificationTest[
    StringContainsQ[ as[ "String" ], "Out[1]= Hold[Throw[Null]]" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtThrow-Output"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Throw[Unevaluated[Throw[Null]], \"tag\"]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> _String,
        "Result" -> HoldCompleteForm @ Hold @ Throw[ Throw @ Null, "tag" ]
    },
    { Throw::nocatch },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtThrow-Tagged"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Break and Continue*)

(* Break and Continue in the code are reported like an uncaught Throw, as the Local method does, and don't escape to a
   loop that runs the evaluator (GH#2001). The evaluator is called in a loop, as in a chat. No tools are selected, so
   that no hint is added to the output after the messages: *)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::Control:: *)
VerificationTest[
    evaluateInLoop // ClearAll;
    evaluateInLoop[ code_String ] := Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        Module[ { result = None },
            Do[ result = WolframLanguageToolEvaluate[ code, All, Method -> "Session", Line -> 1 ], 1 ];
            result
        ]
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-LoopControl-Definitions"
]

VerificationTest[
    evaluateInLoop[ "Break[]" ],
    KeyValuePattern @ {
        "String" -> _String? (StringMatchQ[ "Break::nofwd: " ~~ __ ~~ "\n\nOut[1]= Hold[Break[]]" ]),
        "Result" -> HoldCompleteForm @ Hold @ Break[ ]
    },
    { Break::nofwd },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtBreak-GH#2001"
]

VerificationTest[
    evaluateInLoop[ "Continue[]" ],
    KeyValuePattern @ {
        "String" -> _String? (StringMatchQ[ "Continue::nofwd: " ~~ __ ~~ "\n\nOut[1]= Hold[Continue[]]" ]),
        "Result" -> HoldCompleteForm @ Hold @ Continue[ ]
    },
    { Continue::nofwd },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtContinue-GH#2001"
]

(* Scan doesn't catch Break: *)
VerificationTest[
    evaluateInLoop[ "Scan[If[# > 1, Break[]] &, {1, 2, 3}]" ],
    KeyValuePattern[ "Result" -> HoldCompleteForm @ Hold @ Break[ ] ],
    { Break::nofwd },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-UncaughtBreak-Scan-GH#2001"
]

(* A loop in the code still catches its own Break, and Return is not caught by the loop that catches Break: *)
VerificationTest[
    evaluateInLoop[ "Do[If[i > 2, Break[]]; Print[i], {i, 5}]\nReturn[5]; 2" ],
    KeyValuePattern[
        "String" -> _String? (StringMatchQ[
            "During evaluation of In[1]:= 1\nDuring evaluation of In[1]:= 2\n\nOut[2]= Return[5]"
        ])
    ],
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-CaughtBreak-Return-GH#2001"
]
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Abort*)
VerificationTest[
    WolframLanguageToolEvaluate[ "Abort[]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "Out[1]= $Aborted",
        "Result" -> HoldCompleteForm @ $Aborted
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-Abort"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Kernel Quit*)
VerificationTest[
    WolframLanguageToolEvaluate[ "Exit[]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "General::quit: The kernel quit unexpectedly during evaluation with exit code 0.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-KernelQuit-Exit-Null"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Exit[1]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "General::quit: The kernel quit unexpectedly during evaluation with exit code 1.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-KernelQuit-Exit-1"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Quit[]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "General::quit: The kernel quit unexpectedly during evaluation with exit code 0.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-KernelQuit-Quit-Null"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Quit[1]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "General::quit: The kernel quit unexpectedly during evaluation with exit code 1.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-KernelQuit-Quit-1"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Exit[1]; Print[\"Hello\"]; Quit[2]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "General::quit: The kernel quit unexpectedly during evaluation with exit code 1.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "EdgeCases-KernelQuit-Exit-Stop"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Standard Output/Error Handling*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Messages*)
VerificationTest[
    WolframLanguageToolEvaluate[ "1/0", "String", Method -> "Session" ],
    _String? (StringContainsQ[ "Power::infy: Infinite expression 1/0 encountered." ]),
    { Power::infy },
    SameTest -> MatchQ,
    TestID   -> "MessageFormatting-1"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Message[f::argx, f, Range[1000]]", "String", Method -> "Session" ],
    s_String /; StringLength[ s ] < 500,
    { f::argx },
    SameTest -> MatchQ,
    TestID   -> "MessageFormatting-2"
]

(* Printed lines don't count toward the limit on collected messages: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "Do[Print[i], {i, 12}]; 1/0", "String", Method -> "Session", "Line" -> 1 ],
    _String? (StringContainsQ[ "Power::infy: Infinite expression 1/0 encountered." ]),
    { Power::infy },
    SameTest -> MatchQ,
    TestID   -> "MessageLimit-PrintedLines-GH#1943"
]

(* At most $maxSandboxMessages messages are collected: *)
VerificationTest[
    StringCount[
        WolframLanguageToolEvaluate[
            "Quiet[Do[Message[f::argx, f, i], {i, 15}], General::stop]",
            "String",
            Method -> "Session",
            "Line" -> 1
        ],
        "f::argx"
    ],
    10,
    { f::argx, f::argx, f::argx },
    SameTest -> MatchQ,
    TestID   -> "MessageLimit-Max-GH#1943"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Not Printed*)
(* Messages are printed nowhere, but they're not quiet, so VerificationTest sees them (see evaluationData). The former
   "PropagateMessages" option, which AgentTools gives, is ignored like any unknown option: *)
VerificationTest[
    Module[ { stream, file, result },
        stream = OpenWrite[ ];
        file   = First @ stream;
        result = WithCleanup[
            Block[ { $Messages = { stream } },
                WolframLanguageToolEvaluate[ "First[]", Method -> "Session", "PropagateMessages" -> True ]
            ],
            Close @ stream
        ];
        { result, WithCleanup[ ReadString @ file, DeleteFile @ file ] }
    ],
    { _String? (StringContainsQ[ "First::argt: First called with 0 arguments" ]), EndOfFile },
    { First::argt },
    SameTest -> MatchQ,
    TestID   -> "Messages-NotPrinted"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Print*)
VerificationTest[
    WolframLanguageToolEvaluate[ "Print[\"a\"]; 1+1", "String", Method -> "Session" ],
    _String? (StringMatchQ[ "During evaluation of In["~~NumberString~~"]:= a\n\nOut["~~NumberString~~"]= 2" ]),
    SameTest -> MatchQ,
    TestID   -> "PrintFormatting-1"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*PrintTemporary*)
VerificationTest[
    WolframLanguageToolEvaluate[ "PrintTemporary[\"a\"]; 1+1", "String", Method -> "Session" ],
    _String? (StringMatchQ[ "During evaluation of In["~~NumberString~~"]:= a\n\nOut["~~NumberString~~"]= 2" ]),
    SameTest -> MatchQ,
    TestID   -> "PrintTemporaryFormatting-1"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Echo*)

(* With a front end, Echo writes its cells with CellPrint instead of Print. These tests stand in for a front end:
   $Notebooks is True, and CellPrint records the cells it gets instead of sending them to a front end.
   EchoFormatting-FrontEnd-GH#1899 also checks that Echo's definitions are loaded before the hook, but only if it is
   the first use of Echo in the kernel, as it is now that no earlier test file evaluates Echo. *)
withEchoFrontEnd // Attributes = { HoldFirst };
withEchoFrontEnd[ eval_ ] := Module[ { cells = { } },
    Internal`InheritedBlock[ { CellPrint },
        Unprotect @ CellPrint;
        PrependTo[ DownValues @ CellPrint, HoldPattern @ CellPrint[ cell___ ] :> (AppendTo[ cells, { cell } ]; Null) ];
        Block[ { $Notebooks = True }, { eval, cells } ]
    ]
];

VerificationTest[
    withEchoFrontEnd @ WolframLanguageToolEvaluate[
        "Echo[3]; Print[\"p\"]; 7",
        "String",
        Method -> "Session",
        Line   -> 1
    ],
    { "During evaluation of In[1]:= >> 3\nDuring evaluation of In[1]:= p\n\nOut[1]= 7", { } },
    SameTest -> MatchQ,
    TestID   -> "EchoFormatting-FrontEnd-GH#1899"
]

VerificationTest[
    withEchoFrontEnd @ WolframLanguageToolEvaluate[
        "echoTestX = 0; EchoEvaluation[echoTestX = echoTestX + 1]; EchoLabel[\"x\"][4]; QuietEcho[Echo[99]]; echoTestX",
        "String",
        Method -> "Session",
        Line   -> 1
    ],
    {
        StringJoin[
            "During evaluation of In[1]:= << echoTestX = echoTestX + 1\n",
            "During evaluation of In[1]:= >> 1\n",
            "During evaluation of In[1]:= >> x 4\n\n",
            "Out[1]= 1"
        ],
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "EchoFormatting-FrontEnd-Variants-GH#1899"
]

(* Outside the evaluation, Echo still writes its cell: *)
VerificationTest[
    withEchoFrontEnd[ Echo[ 5 ]; 6 ],
    { 6, { { Cell[ _, "Echo", ___ ] } } },
    SameTest -> MatchQ,
    TestID   -> "EchoFormatting-FrontEnd-AfterEvaluation-GH#1899"
]

(* A cloud kernel has $Notebooks True too (GH#1942). withFakeCloudEvaluator evaluates the code that would be sent to the
   cloud evaluator in this kernel instead, as the evaluator does: *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
withFakeCloudEvaluator // Attributes = { HoldFirst };
withFakeCloudEvaluator[ eval_ ] := Block[
    {
        Wolfram`Chatbook`Sandbox`Private`getCloudEvaluatorAPI,
        Wolfram`Chatbook`Sandbox`Private`$cloudLineNumber = 1,
        $CloudSessionMX = None,
        URLExecute = <|
            "Result"    -> HoldComplete @@ { BinaryDeserialize[ BaseDecode @ Lookup[ #1[ "FormRules" ], "Evaluation" ], ReleaseHold ] },
            "SessionMX" -> ByteArray @ { 0 }
        |> &
    },
    Wolfram`Chatbook`Sandbox`Private`getCloudEvaluatorAPI[ ] = CloudObject[ "https://www.wolframcloud.com/obj/user/test" ];
    eval
];
(* :!CodeAnalysis::EndBlock:: *)

(* EchoEvaluation's input is evaluated once: in Wolfram 15.0, EvaluationData evaluates printed Unevaluated expressions
   again. The CloudObject is made before withEchoFrontEnd sets $Notebooks to True, since loading CloudObject then asks
   for a front end. *)
VerificationTest[
    withFakeCloudEvaluator @ withEchoFrontEnd @ WolframLanguageToolEvaluate[
        "Echo[3]; echoCloudX = 0; EchoEvaluation[echoCloudX = echoCloudX + 1]; Print[\"p\"]; echoCloudX",
        "String",
        Method -> "Cloud",
        Line   -> 1
    ],
    {
        StringJoin[
            "During evaluation of In[1]:= >> 3\n",
            "During evaluation of In[1]:= << echoCloudX = echoCloudX + 1\n",
            "During evaluation of In[1]:= >> 1\n",
            "During evaluation of In[1]:= p\n\n",
            "Out[1]= 1"
        ],
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "EchoFormatting-FrontEnd-Cloud-GH#1942"
]

(* With cells, the hook of cellCapture makes Echo's cell and prints its text. The Echo hook of makeCloudEvaluation is
   not added then, since it would print the text in place of the cell: *)
VerificationTest[
    withFakeCloudEvaluator @ withEchoFrontEnd @ WolframLanguageToolEvaluate[
        "Echo[3]; echoCloudY = 0; EchoEvaluation[echoCloudY = echoCloudY + 1]; Print[\"p\"]; echoCloudY",
        { "String", "Cells" },
        Method -> "Cloud",
        Line   -> 1
    ],
    {
        <|
            "String" -> StringJoin[
                "During evaluation of In[1]:= >> 3\n",
                "During evaluation of In[1]:= << echoCloudY = echoCloudY + 1\n",
                "During evaluation of In[1]:= >> 1\n",
                "During evaluation of In[1]:= p\n\n",
                "Out[1]= 1"
            ],
            "Cells"  -> HoldCompleteForm @ {
                Cell[ BoxData[ "3" ], "Echo" ],
                Cell[ _, "EchoBefore", ___ ],
                Cell[ _, "EchoAfter", ___ ],
                Cell[ BoxData[ "\"p\"" ], "Print", CellLabel -> "During evaluation of In[1]:=" ],
                Cell[ BoxData[ "1" ], "Output", CellLabel -> "Out[1]=" ]
            }
        |>,
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "EchoFormatting-FrontEnd-Cloud-Cells-GH#1942"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cells*)

(* The "Cells" property: the cells that a notebook gets when the code is evaluated in an input cell, held. Print and
   Message cells are labeled with the line of the first input, as the front end labels them with that of the input
   cell. The text is the same as without cells. The chat has no tools here, so the text has no hint to use the
   documentation searcher (an earlier test file in the same kernel can leave the tools of a chat selected): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[
            "1 + 1\nPrint[\"hello\"];\nFirst[{}]\nEcho[2 + 2]\n3 + 3",
            { "Cells", "String" },
            Method -> "Session",
            Line   -> 1
        ]
    ],
    <|
        "Cells" -> HoldCompleteForm @ {
            Cell[ BoxData[ "2" ], "Output", CellLabel -> "Out[1]=" ],
            Cell[ BoxData[ "\"hello\"" ], "Print", CellLabel -> "During evaluation of In[1]:=" ],
            Cell[
                BoxData @ TemplateBox[
                    {
                        "First",
                        "nofirst",
                        "\"\\!\\(\\*RowBox[{\\\"{\\\", \\\"}\\\"}]\\) has zero length and no first element.\"",
                        2,
                        3,
                        _Integer,
                        _Integer,
                        _String
                    },
                    "MessageTemplate",
                    BaseStyle -> "MSG"
                ],
                "Message",
                CellLabel -> "During evaluation of In[1]:="
            ],
            Cell[ BoxData @ RowBox @ { "First", "[", RowBox @ { "{", "}" }, "]" }, "Output", CellLabel -> "Out[3]=" ],
            Cell[ BoxData[ "4" ], "Echo" ],
            Cell[ BoxData[ "4" ], "Output", CellLabel -> "Out[4]=" ],
            Cell[ BoxData[ "6" ], "Output", CellLabel -> "Out[5]=" ]
        },
        "String" -> StringJoin[
            "Out[1]= 2\n\nDuring evaluation of In[2]:= hello\n\nFirst::nofirst: {} has zero length and no first element.",
            "\n\nOut[3]= First[{}]\n\nDuring evaluation of In[4]:= >> 4\n\nOut[4]= 4\n\nOut[5]= 6"
        ]
    |>,
    { First::nofirst },
    SameTest -> MatchQ,
    TestID   -> "Cells-Example-GH#1900"
]

(* Cells are only made when the property is named: *)
VerificationTest[
    KeyExistsQ[ WolframLanguageToolEvaluate[ "Print[1]; 1", All, Method -> "Session" ], "Cells" ],
    False,
    SameTest -> MatchQ,
    TestID   -> "Cells-NotRequested"
]

(* Print gives the boxes of its argument, of SequenceForm of several, or "" of none. PrintTemporary makes no cell,
   since the front end deletes those, but what it prints is in the text. What is printed while $Output is {} makes no
   cell either. Without a line there are no labels. *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Print[]; Print[1, 2, 3]; Print[Style[\"x\", Red]]; PrintTemporary[\"temporary\"]; Block[{$Output = {}}, Print[\"nowhere\"]];",
        { "Cells", "String" },
        Method -> "Session",
        Line   -> None
    ],
    <|
        "Cells" -> HoldCompleteForm @ {
            Cell[ BoxData[ "\"\"" ], "Print" ],
            Cell[
                BoxData @ InterpretationBox[
                    RowBox @ { "1", "\[InvisibleSpace]", "2", "\[InvisibleSpace]", "3" },
                    SequenceForm[ 1, 2, 3 ],
                    Editable -> False
                ],
                "Print"
            ],
            Cell[ BoxData @ StyleBox[ "\"x\"", ___ ], "Print" ]
        },
        "String" -> _String? (StringContainsQ[ "temporary" ])
    |>,
    SameTest -> MatchQ,
    TestID   -> "Cells-Print"
]

(* Message cells are made for the messages that are printed: not for one that is quieted, and only until the
   General::stop of a message *)
VerificationTest[
    Cases[
        ReleaseHold @ WolframLanguageToolEvaluate[
            "Quiet[1/0]; Do[1/0, 5]",
            "Cells",
            Method -> "Session",
            Line   -> None
        ],
        Cell[ BoxData @ TemplateBox[ { symbol_, tag_, ___ }, ___ ], "Message", ___ ] :> symbol <> "::" <> tag
    ],
    { "Power::infy", "Power::infy", "Power::infy", "General::stop" },
    { Power::infy, Power::infy, Power::infy, General::stop },
    SameTest -> MatchQ,
    TestID   -> "Cells-Messages"
]

(* In Session, a message about an Entity, Quantity or the like also gives the hint to use natural language input: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Message[NLTestFunction::bad, DateObject];",
        "String",
        Method -> "Session",
        Line   -> None
    ],
    _String? (StringContainsQ[ "<hint>\nMessages involving DateObject were generated." ]),
    { NLTestFunction::bad },
    SameTest -> MatchQ,
    TestID   -> "Session-NaturalLanguageHint"
]

(* The messages that a General::stop stops are not shown, so they don't use up the messages that are searched for the
   hint: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Do[1/0, 20]; Message[NLTestFunction::bad, DateObject];",
        "String",
        Method -> "Session",
        Line   -> None
    ],
    _String? (StringContainsQ[ "<hint>\nMessages involving DateObject were generated." ]),
    { Power::infy, Power::infy, Power::infy, General::stop, NLTestFunction::bad },
    SameTest -> MatchQ,
    TestID   -> "Session-NaturalLanguageHint-AfterStop"
]

(* The cells of Echo and its relatives are what they write in a notebook, and what they print is in the text: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Echo[1, \"label\"]; EchoTiming[2]; EchoEvaluation[1 + 2]; QuietEcho[Echo[4]];",
        { "Cells", "String" },
        Method -> "Session",
        Line   -> None
    ],
    <|
        "Cells" -> HoldCompleteForm @ {
            Cell[ BoxData @ RowBox @ { TagBox[ "\"label\"", "EchoLabel" ], "  ", "1" }, "Echo" ],
            Cell[ BoxData[ _String ], "EchoTiming" ],
            Cell[ BoxData @ RowBox @ { "1", "+", "2" }, "EchoBefore", ___ ],
            Cell[ BoxData @ TagBox[ TooltipBox[ "3", RowBox @ { "1", "+", "2" } ], ___ ], "EchoAfter", ___ ]
        },
        "String" -> _String? (StringContainsQ[ ">> label 1" ])
    |>,
    SameTest -> MatchQ,
    TestID   -> "Cells-Echo"
]

(* With a front end (see withEchoFrontEnd), Echo's cell is not written to the notebook either: *)
VerificationTest[
    withEchoFrontEnd @ WolframLanguageToolEvaluate[
        "Echo[3]; Print[\"p\"]; 7",
        { "String", "Cells" },
        Method -> "Session",
        Line   -> 1
    ],
    {
        <|
            "String" -> "During evaluation of In[1]:= >> 3\nDuring evaluation of In[1]:= p\n\nOut[1]= 7",
            "Cells"  -> HoldCompleteForm @ {
                Cell[ BoxData[ "3" ], "Echo" ],
                Cell[ BoxData[ "\"p\"" ], "Print", CellLabel -> "During evaluation of In[1]:=" ],
                Cell[ BoxData[ "7" ], "Output", CellLabel -> "Out[1]=" ]
            }
        |>,
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "Cells-Echo-FrontEnd"
]

(* Output cells are labeled with the form of $OutputForms that a result has, and a text form is a text cell. OutputForm
   and TextForm give OutputFormData, and StandardForm and TraditionalForm format the expression in that form. A result
   that is Null or suppressed with a semicolon has no output cell. *)
VerificationTest[
    WolframLanguageToolEvaluate[
        StringRiffle[
            {
                "cellsTestX // InputForm",
                "{{1, 2}, {3, 4}} // MatrixForm",
                "Sequence[]",
                "cellsTestY = 1;",
                "Null",
                "cellsTestX^2 // TextForm",
                "cellsTestX^2 // StandardForm",
                "cellsTestX^2 // TraditionalForm"
            },
            "\n"
        ],
        "Cells",
        Method -> "Session",
        Line   -> 1
    ],
    HoldCompleteForm @ {
        Cell[ "cellsTestX", "Output", CellLabel -> "Out[1]//InputForm=" ],
        Cell[ BoxData @ TagBox[ _, _ ], "Output", CellLabel -> "Out[2]//MatrixForm=" ],
        Cell[ BoxData @ RowBox @ { "Sequence", "[", "]" }, "Output", CellLabel -> "Out[3]=" ],
        Cell[ OutputFormData[ "cellsTestX^2", _String ], "Output", CellLabel -> "Out[6]//TextForm=" ],
        Cell[ BoxData @ SuperscriptBox[ "cellsTestX", "2" ], "Output", CellLabel -> "Out[7]//StandardForm=" ],
        Cell[ BoxData @ FormBox[ SuperscriptBox[ "cellsTestX", "2" ], TraditionalForm ], "Output", CellLabel -> "Out[8]//TraditionalForm=" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Cells-Outputs"
]

(* A long result in a text form is broken into lines once, as the front end breaks it: *)
VerificationTest[
    With[ { cells = ReleaseHold @ WolframLanguageToolEvaluate[ "Range[100] // InputForm", "Cells", Method -> "Session", Line -> None ] },
        {
            cells,
            StringDelete[ cells[[ 1, 1 ]], WhitespaceCharacter ] === StringDelete[ ToString[ Range[ 100 ], InputForm ], WhitespaceCharacter ],
            StringFreeQ[ cells[[ 1, 1 ]], "\\" ]
        }
    ],
    { { Cell[ _String? (StringContainsQ[ "\n" ]), "Output" ] }, True, True },
    SameTest -> MatchQ,
    TestID   -> "Cells-TextForm-LineBreaks"
]

(* What formatting an output prints, and the messages that it gives, make cells, as in the front end: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Format[cellsTestObject[]] := (Print[\"formatting\"]; Message[cellsTestObject::fmt]; \"object\"); cellsTestObject[]",
        "Cells",
        Method -> "Session",
        Line   -> None
    ],
    HoldCompleteForm @ {
        Cell[ BoxData[ "\"formatting\"" ], "Print" ],
        Cell[ BoxData @ TemplateBox[ { "cellsTestObject", "fmt", ___ }, ___ ], "Message" ],
        Cell[ BoxData[ "\"object\"" ], "Output" ]
    },
    { cellsTestObject::fmt },
    SameTest -> MatchQ,
    TestID   -> "Cells-Formatting"
]

(* The size of an output cell is limited as in the front end. Without a line, no output is stored to show in full, so
   its buttons are given another session, for which they say that the output is not available. *)
VerificationTest[
    With[ { cells = ReleaseHold @ WolframLanguageToolEvaluate[ "Range[10^5]", "Cells", Method -> "Session", Line -> None ] },
        { cells, ByteCount @ cells < 100000 }
    ],
    { { Cell[ BoxData @ TemplateBox[ KeyValuePattern[ "sessionID" -> None ], "OutputSizeLimitTemplate" ], "Output" ] }, True },
    SameTest -> MatchQ,
    TestID   -> "Cells-OutputSizeLimit"
]

(* Input that can't be parsed gives its messages and no output: *)
VerificationTest[
    Cases[
        ReleaseHold @ WolframLanguageToolEvaluate[ "1 + 1\n2 + ", "Cells", Method -> "Session", Line -> None ],
        Cell[ _, style_, ___ ] :> style
    ],
    { "Message".. },
    { ToExpression::sntxi },
    SameTest -> MatchQ,
    TestID   -> "Cells-SyntaxError"
]

(* An input that is stopped has an output, also if it is suppressed, as an abort has in the front end: *)
VerificationTest[
    Cases[
        ReleaseHold @ WolframLanguageToolEvaluate[ "Print[1]; Pause[5];", "Cells", Method -> "Session", Line -> None, "TimeConstraint" -> 1 ],
        Cell[ _, style_, ___ ] :> style
    ],
    { "Print", "Output" },
    SameTest -> MatchQ,
    TestID   -> "Cells-TimeConstraint"
]

(* The time constraint can be any positive number of seconds or a time quantity, as for the evaluator tool: *)
VerificationTest[
    {
        WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Session", "TimeConstraint" -> 2.5 ],
        WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Session", "TimeConstraint" -> Quantity[ 1, "Minutes" ] ]
    },
    { HoldCompleteForm[ 2 ], HoldCompleteForm[ 2 ] },
    SameTest -> MatchQ,
    TestID   -> "TimeConstraint-Values"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Session", "TimeConstraint" -> # ] & /@
        { Quantity[ 0, "Seconds" ], Quantity[ 2, "Meters" ] },
    { Failure[ "WolframLanguageToolEvaluate::InvalidOptionValue", _ ], Failure[ "WolframLanguageToolEvaluate::InvalidOptionValue", _ ] },
    { WolframLanguageToolEvaluate::InvalidOptionValue, WolframLanguageToolEvaluate::InvalidOptionValue },
    SameTest -> MatchQ,
    TestID   -> "TimeConstraint-InvalidQuantity"
]

(* As plain data (for writing the cells of a sandboxed evaluator into a notebook), a Message cell is its text and a
   Print cell has no InterpretationBox: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$plainEvaluationCells = True },
        WolframLanguageToolEvaluate[ "Print[1, 2]; 1/0", "Cells", Method -> "Session", Line -> None ]
    ],
    HoldCompleteForm @ {
        Cell[ BoxData @ RowBox @ { "1", "\[InvisibleSpace]", "2" }, "Print" ],
        Cell[
            BoxData @ RowBox @ {
                StyleBox[ RowBox @ { "Power", "::", "infy" }, "MessageName" ],
                ": ",
                "\"Infinite expression 1/0 encountered.\""
            },
            "Message",
            "MSG"
        ],
        Cell[ BoxData[ "ComplexInfinity" ], "Output" ]
    },
    { Power::infy },
    SameTest -> MatchQ,
    TestID   -> "Cells-Plain"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Regression Tests*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Override Catch/Throw Tag Forcing*)
VerificationTest[
    WolframLanguageToolEvaluate[ "ContinuedFraction[Pi, 5]", "Result", Method -> "Session" ],
    HoldCompleteForm @ { 3, 7, 15, 1, 292 },
    SameTest -> MatchQ,
    TestID   -> "RegressionTests-OverrideTagForcing"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Messages that kernel code does not print*)
(* Kernel code like NIntegrate can keep its messages from being printed without Quiet (here Power::infy), so a normal
   evaluation prints no message: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "NIntegrate[Sin[x]/x, {x, 0, 10}]", "String", Method -> "Session", Line -> None ],
    _String? (StringMatchQ[ NumberString ]),
    SameTest -> MatchQ,
    TestID   -> "UnprintedMessages-NIntegrate-GH#1925"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[
            "{First[{}], NIntegrate[Sin[x]/x, {x, 0, 10}]}",
            "String",
            Method -> "Session",
            Line   -> None
        ]
    ],
    _String? (StringMatchQ[ "First::nofirst: {} has zero length and no first element.\n\n{First[{}], "~~NumberString~~"}" ]),
    { First::nofirst },
    SameTest -> MatchQ,
    TestID   -> "UnprintedMessages-Printed-GH#1925"
]

VerificationTest[
    WolframLanguageToolEvaluate[
        "FullSimplify[Integrate[a + b Log[c Log[d x^n]^p], x], {d>0, x>0, n!=0}]",
        Method -> "Session"
    ],
    _String? (StringFreeQ[ "::" ]),
    SameTest -> MatchQ,
    TestID   -> "UnprintedMessages-FullSimplify"
]

(* A Quiet around the evaluation does not quiet the messages of the code: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        Quiet @ WolframLanguageToolEvaluate[ "First[{}]", "String", Method -> "Session", Line -> None ]
    ],
    "First::nofirst: {} has zero length and no first element.\n\nFirst[{}]",
    { First::nofirst },
    SameTest -> MatchQ,
    TestID   -> "UnprintedMessages-OuterQuiet"
]

(* The messages of the code are not added to $MessageList outside of it, and General::stop only counts those of each
   input: *)
VerificationTest[
    Block[ { $MessageList = { } },
        {
            WolframLanguageToolEvaluate[ "Do[1/0, 2]\nDo[1/0, 2]", "String", Method -> "Session", Line -> None ],
            $MessageList
        }
    ],
    { _String? (StringCount[ #, "Power::infy" ] === 4 && StringFreeQ[ #, "General::stop" ] &), { } },
    { Power::infy, Power::infy, Power::infy, Power::infy },
    SameTest -> MatchQ,
    TestID   -> "UnprintedMessages-MessageList"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Auto-Correct Rewriting Valid FreeformPrompt Syntax*)
(* The optional second argument constrains what the query parses to. Auto-correct rules used to treat it as a
   hallucination and strip it, taking the surrounding code with it, leaving something that could not evaluate. *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "QuantityMagnitude[EntityValue[\[FreeformPrompt][\"France\", Entity], \"Population\"]]",
        "Result",
        Method -> "Session"
    ],
    HoldCompleteForm[ _Integer ],
    SameTest -> MatchQ,
    TestID   -> "RegressionTests-FreeformPromptTypeSpecifier"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Multiple Inputs*)

(* Like an interactive kernel session, each top-level expression is a separate input with its own line number. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Outputs*)
VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1\n2 + 2", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= 2\n\nOut[2]= 4", "Result" -> HoldCompleteForm[ 4 ] },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Outputs"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "multipleInputsX = 1;\nmultipleInputsX + 1", "String", Method -> "Session", Line -> 1 ],
    "Out[2]= 2",
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Suppressed"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Print[\"a\"]\n1 + 1", "String", Method -> "Session", Line -> 1 ],
    "During evaluation of In[1]:= a\n\nOut[2]= 2",
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-NullResult"
]

(* The last output is shown when there would otherwise be no outputs: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "multipleInputsA = 1;\nmultipleInputsB = 2;", "String", Method -> "Session", Line -> 1 ],
    "Out[2]= Null",
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-AllSuppressed"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "(* nothing to evaluate *)", "String", Method -> "Session", Line -> 1 ],
    "Out[1]= Null",
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-OnlyComments"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "5\n% + 1", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= 5\n\nOut[2]= 6", "Result" -> HoldCompleteForm[ 6 ] },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-PreviousOutput"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Print[\"a\"]; 1\nPrint[\"b\"]; 2", "String", Method -> "Session", Line -> 1 ],
    "During evaluation of In[1]:= a\n\nOut[1]= 1\n\nDuring evaluation of In[2]:= b\n\nOut[2]= 2",
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-PrintLabels"
]

(* No tools are selected, so that the text has no hint to use the documentation searcher (an earlier test file in the
   same kernel can leave the tools of a chat selected). The other tests of the text of messages do the same. *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[ "1/0\n1/0", "String", Method -> "Session", Line -> 1 ]
    ],
    StringJoin[
        "Power::infy: Infinite expression 1/0 encountered.\n\nOut[1]= ComplexInfinity\n\n",
        "Power::infy: Infinite expression 1/0 encountered.\n\nOut[2]= ComplexInfinity"
    ],
    { Power::infy, Power::infy },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Messages"
]

VerificationTest[
    WolframLanguageToolEvaluate[ HoldComplete[ 1 + 1; 2 + 2 ], "Result", Method -> "Session" ],
    HoldCompleteForm[ 4 ],
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-HeldInput"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Line Numbers*)

(* The "Line" property gives the line number for the next input, including inputs without outputs: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "1\n2;\n3", "Line", Method -> "Session", Line -> 5 ],
    8,
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-Next"
]

VerificationTest[
    line = WolframLanguageToolEvaluate[ "1\n2", "Line", Method -> "Session", Line -> 1 ];
    WolframLanguageToolEvaluate[ "3", "String", Method -> "Session", Line -> line ],
    "Out[3]= 3",
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-Chained"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "Line" -> 2 },
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-AllProperties"
]

(* Evaluations can change the line number: *)
VerificationTest[
    WolframLanguageToolEvaluate[ HoldComplete[ $Line-- ], "Line", Method -> "Session", Line -> 5 ],
    5,
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-Modified"
]

(* Held input records its output like any other input: *)
VerificationTest[
    WolframLanguageToolEvaluate[ HoldComplete[ 5 ], "String", Method -> "Session", Line -> 1 ];
    WolframLanguageToolEvaluate[ "% + 1", "Result", Method -> "Session", Line -> 2 ],
    HoldCompleteForm[ 6 ],
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-HeldInput"
]

(* With "Line" -> None, an evaluation does not use a line number or record history: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        HoldComplete[ Print[ "a" ]; 1 + 1 ],
        { "String", "Line" },
        Method -> "Session",
        Line   -> None
    ],
    <| "String" -> "a\n\n2", "Line" -> _Integer |>,
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-None"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "7", "String", Method -> "Session", Line -> 10 ];
    WolframLanguageToolEvaluate[ HoldComplete[ 8 ], "Result", Method -> "Session", Line -> None ];
    WolframLanguageToolEvaluate[ "%", "Result", Method -> "Session", Line -> 11 ],
    HoldCompleteForm[ 7 ],
    SameTest -> MatchQ,
    TestID   -> "LineNumbers-None-NoHistory"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Stopping Evaluation*)
VerificationTest[
    as = WolframLanguageToolEvaluate[
        "1 + 1\nPause[5]\n3 + 3",
        All,
        Method           -> "Session",
        Line             -> 1,
        "TimeConstraint" -> 1
    ],
    KeyValuePattern @ {
        "String" -> _String? (StringStartsQ[ "Out[1]= 2\n\nOut[2]= Failure[\"EvaluationTimeExceeded\"" ]),
        "Result" -> HoldCompleteForm @ Failure[ "EvaluationTimeExceeded", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-TimeConstraint"
]

VerificationTest[
    StringFreeQ[ as[ "String" ], "Out[3]" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-TimeConstraint-Stopped"
]

VerificationTest[
    as = WolframLanguageToolEvaluate[
        "1 + 1\nLength @ Range[10^6]\n3 + 3",
        All,
        Method             -> "Session",
        Line               -> 1,
        "MemoryConstraint" -> 10^6
    ],
    KeyValuePattern @ {
        "String" -> _String? (StringStartsQ[ "Out[1]= 2\n\nOut[2]= Failure[\"MemoryConstraintExceeded\"" ]),
        "Result" -> HoldCompleteForm @ Failure[
            "MemoryConstraintExceeded",
            KeyValuePattern[ "MessageParameters" -> { 1000000 } ]
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-MemoryConstraint"
]

VerificationTest[
    StringFreeQ[ as[ "String" ], "Out[3]" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-MemoryConstraint-Stopped"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Length @ Range[10^6]", "Result", Method -> "Session", MemoryConstraint -> 10^6 ],
    HoldCompleteForm @ Failure[ "MemoryConstraintExceeded", _ ],
    SameTest -> MatchQ,
    TestID   -> "MemoryConstraint-SystemSymbol"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Length @ Range[10^6]", "Result", Method -> "Session", "MemoryConstraint" -> # ] & /@
        { Automatic, Infinity, 10^8 },
    { HoldCompleteForm[ 1000000 ], HoldCompleteForm[ 1000000 ], HoldCompleteForm[ 1000000 ] },
    SameTest -> MatchQ,
    TestID   -> "MemoryConstraint-NotExceeded"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1", Method -> "Session", "MemoryConstraint" -> -1 ],
    Failure[ "WolframLanguageToolEvaluate::InvalidOptionValue", _ ],
    { WolframLanguageToolEvaluate::InvalidOptionValue },
    SameTest -> MatchQ,
    TestID   -> "MemoryConstraint-InvalidValue"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1\nAbort[]\n3 + 3", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= 2\n\nOut[2]= $Aborted", "Result" -> HoldCompleteForm @ $Aborted },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Abort"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "1 + 1\nQuit[]\n3 + 3", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ {
        "String" -> "Out[1]= 2\n\nGeneral::quit: The kernel quit unexpectedly during evaluation with exit code 0.",
        "Result" -> Failure[ "KernelQuit", _ ]
    },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Quit"
]

(* An uncaught throw only affects its own input: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[ "Throw[1]\n2 + 2", All, Method -> "Session", Line -> 1 ]
    ],
    KeyValuePattern @ {
        "String" -> _String? (StringEndsQ[ "Out[1]= Hold[Throw[1]]\n\nOut[2]= 4" ]),
        "Result" -> HoldCompleteForm[ 4 ]
    },
    { Throw::nocatch },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Throw"
]

(* So does an uncaught Break (GH#2001): *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::Control:: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        Module[ { result = None },
            Do[ result = WolframLanguageToolEvaluate[ "1 + 1\nBreak[]\n3 + 3", All, Method -> "Session", Line -> 1 ], 1 ];
            result
        ]
    ],
    KeyValuePattern @ {
        "String" -> _String? (StringMatchQ[ "Out[1]= 2\n\nBreak::nofwd: " ~~ __ ~~ "\n\nOut[2]= Hold[Break[]]\n\nOut[3]= 6" ]),
        "Result" -> HoldCompleteForm[ 6 ]
    },
    { Break::nofwd },
    SameTest -> MatchQ,
    TestID   -> "MultipleInputs-Break-GH#2001"
]
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Parsing*)

(* Each input is parsed right before it's evaluated, so symbols are created in the context that's current at that
   point, and contexts added to $ContextPath by earlier inputs are used. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Packages*)
VerificationTest[
    WolframLanguageToolEvaluate[
        "\
BeginPackage[\"ChatbookTestPackage1`\"];
TestAddOne::usage = \"TestAddOne[x] adds one to x.\";

TestAddOne[testArg_] :=
    Module[{testLocal},
        testLocal = 1;
        testArg + testLocal
    ]

EndPackage[];

ChatbookTestPackage1`TestAddOne[3]",
        All,
        Method -> "Session",
        Line   -> 1
    ],
    KeyValuePattern @ { "String" -> "Out[5]= 4", "Result" -> HoldCompleteForm[ 4 ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-Package"
]

VerificationTest[
    { Context @ ChatbookTestPackage1`TestAddOne, Names[ "Global`TestAddOne" ] },
    { "ChatbookTestPackage1`", { } },
    SameTest -> MatchQ,
    TestID   -> "Parsing-Package-Context"
]

VerificationTest[
    testPackageFile = Export[
        FileNameJoin @ { $TemporaryDirectory, "ChatbookTestPackage2.wl" },
        "\
BeginPackage[\"ChatbookTestPackage2`\"];
TestDouble::usage = \"TestDouble[x] doubles x.\";
Begin[\"`Private`\"];
TestDouble[testArg_] := 2 testArg;
End[];
EndPackage[];
",
        "Text"
    ],
    _String? FileExistsQ,
    SameTest -> MatchQ,
    TestID   -> "Parsing-LoadPackage-CreateFile"
]

(* Functions from a package that's loaded by a previous input can be used without their full name: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Get[" <> ToString[ testPackageFile, InputForm ] <> "];\nTestDouble[3]",
        All,
        Method -> "Session",
        Line   -> 1
    ],
    KeyValuePattern @ { "String" -> "Out[2]= 6", "Result" -> HoldCompleteForm[ 6 ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-LoadPackage"
]

VerificationTest[
    Names[ "Global`TestDouble" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Parsing-LoadPackage-NoGlobalSymbol"
]

VerificationTest[
    DeleteFile @ testPackageFile,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Parsing-LoadPackage-Cleanup"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Natural Language Input*)
VerificationTest[
    as = WolframLanguageToolEvaluate[
        "\[FreeformPrompt][\"France\", Entity]\n\[FreeformPrompt][\"Germany\", Entity]",
        All,
        Method -> "Session",
        Line   -> 1
    ],
    KeyValuePattern @ { "Result" -> HoldCompleteForm @ Entity[ "Country", "Germany" ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-NaturalLanguageInput"
]

VerificationTest[
    StringMatchQ[
        as[ "String" ],
        StringExpression[
            "During evaluation of In[1]:= [INFO] Interpreted \"France\" as: Entity[\"Country\", \"France\"]\n\n",
            "Out[1]= Entity[\"Country\", \"France\"]\n\n",
            "During evaluation of In[2]:= [INFO] Interpreted \"Germany\" as: Entity[\"Country\", \"Germany\"]\n\n",
            "Out[2]= Entity[\"Country\", \"Germany\"]"
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Parsing-NaturalLanguageInput-String"
]

(* Interpretations are inserted without being evaluated: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "Hold[\[FreeformPrompt][\"France\", Entity]]", "Result", Method -> "Session" ],
    HoldCompleteForm @ Hold @ Entity[ "Country", "France" ],
    SameTest -> MatchQ,
    TestID   -> "Parsing-NaturalLanguageInput-Held"
]

VerificationTest[
    WolframLanguageToolEvaluate[ { "ImageDimensions[", RandomImage[ ], "]\n1 + 1" }, All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= {150, 150}\n\nOut[2]= 2", "Result" -> HoldCompleteForm[ 2 ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-MultimodalInput"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Folded Code*)

(* Code that the AI folded with an <Iconize> tag is evaluated as if it were written normally: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "{1, <Iconize label='more'>2, 3</Iconize>, 2 * <Iconize>1 + 2</Iconize>, f[<Iconize label='none'></Iconize>]}",
        "Result",
        Method -> "Session"
    ],
    HoldCompleteForm @ { 1, 2, 3, 6, f[ ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-FoldedCode"
]

(* A line break in one expression doesn't end it, and a fold that only has a comment is nothing: *)
VerificationTest[
    WolframLanguageToolEvaluate[ #, "Result", Method -> "Session" ] & /@ {
        "Solve[<Iconize label='equation'>\n  x^2\n  + 2 x\n  - 3 == 0\n</Iconize>, x]",
        "f[1, <Iconize label='options'>(* the same as above *)</Iconize>]"
    },
    { HoldCompleteForm @ { { x -> -3 }, { x -> 1 } }, HoldCompleteForm @ f[ 1 ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-FoldedCode-MultilineExpression"
]

(* Folded statements are evaluated in order with the rest of the input. The ones on separate lines are separate, and code
   after the tag is another statement if the last one in it ends with a semicolon: *)
VerificationTest[
    WolframLanguageToolEvaluate[ #, "Result", Method -> "Session" ] & /@ {
        "Module[{a, b}, <Iconize label='setup'>a = 2; b = 3</Iconize>; a^b]",
        "Module[{a, b}, <Iconize label='setup'>\n    a = 2 (* base *)\n    b =\n        3\n</Iconize>; a^b]",
        "<Iconize label='setup'>\nfoldedBase = 2;\nfoldedPower = 3;\n</Iconize>\nfoldedBase^foldedPower",
        "Module[{a, b},\n    <Iconize label='setup'>\n        a = 2;\n        b = 3;\n    </Iconize>\n    a^b\n]",
        "Module[{a, b},\n    <Iconize label='setup'>\n        a = 2; (* base *)\n        b = 3; (* power *)\n    </Iconize>\n    a^b\n]",
        "<Iconize>foldedBase = 2;</Iconize> <Iconize>foldedPower = 3;</Iconize> foldedBase^foldedPower"
    },
    { HoldCompleteForm[ 8 ] .. },
    SameTest -> MatchQ,
    TestID   -> "Parsing-FoldedCode-Statements"
]

(* Tags inside of a fold are left out, and nothing is evaluated early: *)
VerificationTest[
    WolframLanguageToolEvaluate[
        "Hold[<Iconize label='outer'>{<Iconize label='inner'>1 + 1</Iconize>}</Iconize>]",
        "Result",
        Method -> "Session"
    ],
    HoldCompleteForm @ Hold @ { 1 + 1 },
    SameTest -> MatchQ,
    TestID   -> "Parsing-FoldedCode-Nested"
]

(* The link in a trimmed fold is the expression, also if it's a Sequence: *)
VerificationTest[
    With[
        {
            data = Range[ 1000 ],
            text = StringDelete[ CellToString @ Cell[ BoxData @ #, "Input" ], "```wl\n" | "\n```" ] &
        },
        WolframLanguageToolEvaluate[
            StringJoin[
                "{Total[", text @ ToBoxes @ Iconize[ data, "data" ], "], ",
                "Length[{", text @ MakeBoxes @ IconizedObject[ Sequence[ 1, data ], "options" ], "}]}"
            ],
            "Result",
            Method -> "Session"
        ]
    ],
    HoldCompleteForm @ { 500500, 2 },
    SameTest -> MatchQ,
    TestID   -> "Parsing-FoldedCode-Links"
]

(* An IconizedObject in code is what it is: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "Head[IconizedObject[{1, 2, 3}, \"data\"]]", "Result", Method -> "Session" ],
    HoldCompleteForm[ IconizedObject ],
    SameTest -> MatchQ,
    TestID   -> "Parsing-IconizedObject"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Undefined Symbols*)

(* Undefined symbols are given as a hint, not as a message (which would be a Message cell). The hint suggests the
   documentation searcher only if the chat has it. *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[ "UndefinedTestFunction1[1]", { "String", "Cells" }, Method -> "Session", Line -> 1 ]
    ],
    <|
        "String" -> "Out[1]= UndefinedTestFunction1[1]\n\n<system-hints>\n<hint>\nWarning: Global symbol UndefinedTestFunction1 is undefined.\n</hint>\n</system-hints>",
        "Cells"  -> HoldCompleteForm @ { Cell[ _BoxData, "Output", CellLabel -> "Out[1]=" ] }
    |>,
    SameTest -> MatchQ,
    TestID   -> "Parsing-UndefinedSymbols"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| "DocumentationSearcher" -> True |> },
        WolframLanguageToolEvaluate[
            "UndefinedTestFunction2[1] + UndefinedTestFunction2[2] + UndefinedTestFunction3[3]",
            "String",
            Method -> "Session",
            Line   -> 1
        ]
    ],
    _String? (StringContainsQ[ "<hint>\nWarning: Global symbols UndefinedTestFunction2, UndefinedTestFunction3 are undefined. Use the documentation searcher tool to find alternatives.\n</hint>" ]),
    SameTest -> MatchQ,
    TestID   -> "Parsing-UndefinedSymbols-NoDuplicates"
]

(* Symbols that are defined in the same input are not undefined: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "DefinedTestFunction1[x_] := x + 1; DefinedTestFunction1[1]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= 2", "Result" -> HoldCompleteForm[ 2 ] },
    SameTest -> MatchQ,
    TestID   -> "Parsing-UndefinedSymbols-DefinedInInput"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Module[{LocalTestSymbol = 1}, LocalTestSymbol + 1]", "String", Method -> "Session", Line -> 1 ],
    "Out[1]= 2",
    SameTest -> MatchQ,
    TestID   -> "Parsing-UndefinedSymbols-Localized"
]

(* Like a printed message, an undefined symbol makes the result unverified and adds the Retry hint: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        Lookup[
            WolframLanguageToolEvaluate[ #, All, Method -> "Session", Line -> 1, "AppendRetryNotice" -> True ],
            { "Verified", "String" }
        ] & /@ { "UndefinedTestFunction4[1]", "1/0", "1 + 1" }
    ],
    {
        { False, _String? (StringContainsQ[ "you MUST write /retry" ]) },
        { False, _String? (StringContainsQ[ "you MUST write /retry" ]) },
        { True, "Out[1]= 2" }
    },
    { Power::infy },
    SameTest -> MatchQ,
    TestID   -> "Parsing-UndefinedSymbols-Retry"
]

(* A printed message gives a hint to use the documentation searcher, if the chat has it: *)
VerificationTest[
    Function[ tools,
        Block[ { Wolfram`Chatbook`Common`$selectedTools = tools },
            StringContainsQ[
                WolframLanguageToolEvaluate[ "1/0", "String", Method -> "Session", Line -> 1 ],
                "<hint>\nMessages were generated which may indicate errors. Use the documentation searcher tool to find solutions.\n</hint>"
            ]
        ]
    ] /@ { <| "DocumentationSearcher" -> True |>, <| |> },
    { True, False },
    { Power::infy, Power::infy },
    SameTest -> MatchQ,
    TestID   -> "Messages-DocumentationSearcherHint"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Expression URI Hint*)

(* A result that is shown with expression URIs comes with one hint, which tells the model how to show them and how to
   use them in code. The result string of code, with the hint enabled: *)
uriHintString[ code_String ] :=
    WolframLanguageToolEvaluate[ code, "String", Method -> "Session", Line -> 1, "DisabledHints" -> None ];

(* The URIs of the image links in the output of a result string: *)
outputURIs[ string_String ] := StringCases[
    First @ StringSplit[ string, "<system-hints>" ],
    "](" ~~ uri: (WordCharacter.. ~~ "://content-" ~~ WordCharacter..) ~~ ")" :> uri
];

(* The URIs that the hints of a result string give as image links, and those that they give as references for code: *)
uriHintURIs[ string_String ] := With[
    { hints = StringJoin @ StringCases[ string, "<system-hints>" ~~ h__ ~~ "</system-hints>" :> h ] },
    {
        StringCases[ hints, "![label](" ~~ uri: Except[ ")" ].. ~~ ")" :> uri ],
        StringCases[ hints, "<!" ~~ uri: Except[ "!" ].. ~~ "!>" :> uri ]
    }
];

(* The number of hints of a result string, the number of image links in its output, whether the hint gives exactly
   these URIs as links and as references, and the number of its sentences: *)
uriHints[ string_String ] := With[ { uris = outputURIs @ string },
    {
        StringCount[ string, "<hint>" ],
        Length @ uris,
        uriHintURIs @ string === { uris, uris },
        StringCount[ string, "Write " ]
    }
];

(* The hint is disabled by default, so that the result of other callers (e.g. the MCP server) is unchanged: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "Plot[Sin[x], {x, 0, 1}]", "String", Method -> "Session", Line -> 1 ],
    _String? (StringMatchQ[ "Out[1]= ![Graphics](attachment://content-" ~~ WordCharacter.. ~~ ")" ]),
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-DisabledByDefault"
]

(* One URI is named in one sentence. It can stand for a part of the output, so the hint speaks of "the corresponding
   expression": *)
VerificationTest[
    With[ { string = uriHintString[ "Plot[Sin[x], {x, 0, 1}]" ] },
        With[ { uri = First @ outputURIs @ string },
            {
                uriHints @ string,
                StringEndsQ[
                    string,
                    "<hint>\nWrite ![label](" <> uri <> ") in your response to show the corresponding expression to \
the user, and <!" <> uri <> "!> in evaluator inputs or WL code blocks to use it as an expression." <>
                        "\n</hint>\n</system-hints>"
                ]
            }
        ]
    ],
    { { 1, 1, True, 1 }, True },
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-Graphics"
]

(* Two or three URIs are named in two sentences, one for the response and one for code. More are listed, so that each
   one only adds its link and its reference: *)
VerificationTest[
    Function[ string, { uriHints @ string, StringContainsQ[ string, "Write any of the following" ] } ] /@
        uriHintString /@ {
            "Table[Image[{{k / 20.}}], {k, 2}]",
            "Table[Image[{{k / 20.}}], {k, 3}]",
            "ImagePartition[Image[Table[20 i + j, {i, 20}, {j, 20}] / 420.], 5]"
        },
    { { { 1, 2, True, 2 }, False }, { { 1, 3, True, 2 }, False }, { { 1, 16, True, 2 }, True } },
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-SeveralURIs"
]

(* A result that is shown as text but has formatting gets a URI for the formatted result: *)
VerificationTest[
    uriHintURIs @ uriHintString[ "MatrixForm[{{1, 2}, {3, 4}}]" ],
    { { u_String }, { u_String } } /; StringStartsQ[ u, "expression://content-" ],
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-FormattedResult"
]

VerificationTest[
    uriHintString[ "Range[10]" ],
    "Out[1]= {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}",
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-SimpleResult"
]

(* With "AppendURIPrompt" (the Notebook Assistant), the URI of a result has the scheme of the result, so a DynamicModule
   result, which the output shows as ![Content](dynamic://...), gets that URI and one sentence. A plot gets one
   sentence, and a list of two plots two sentences that name both: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$toolOptions = <| "WolframLanguageEvaluator" -> <| "AppendURIPrompt" -> True |> |> },
        uriHints /@ uriHintString /@ {
            "DynamicModule[{x = 1}, Dynamic[x]]",
            "Plot[Sin[x], {x, 0, 1}]",
            "Table[Plot[Sin[k x], {x, 0, 1}], {k, 2}]"
        }
    ],
    { { 1, 1, True, 1 }, { 1, 1, True, 1 }, { 1, 2, True, 2 } },
    SameTest -> MatchQ,
    TestID   -> "ExpressionURIHint-AppendURIPrompt"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Auto-Correcting Input*)

(* Missing closers are added at the end of the line when adding them at the end of the input would join lines: *)
VerificationTest[
    WolframLanguageToolEvaluate[ "autoCorrectList = {1, 2, 3\nTotal[autoCorrectList]", All, Method -> "Session", Line -> 1 ],
    KeyValuePattern @ { "String" -> "Out[1]= {1, 2, 3}\n\nOut[2]= 6", "Result" -> HoldCompleteForm[ 6 ] },
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-ClosersEndOfLine"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Total[{1, 2, 3", "Result", Method -> "Session" ],
    HoldCompleteForm[ 6 ],
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-MissingClosers"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "Total[{1, 2, 3]", "Result", Method -> "Session" ],
    HoldCompleteForm[ 6 ],
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-MismatchedBrackets"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "StringLength['hello'", "Result", Method -> "Session" ],
    HoldCompleteForm[ 5 ],
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-SingleQuotes"
]

VerificationTest[
    WolframLanguageToolEvaluate[ "// add the numbers\n1 + 1", "Result", Method -> "Session" ],
    HoldCompleteForm[ 2 ],
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-LineComments"
]

(* Input with a syntax error that can't be fixed is not partially evaluated: *)
VerificationTest[
    as = Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        WolframLanguageToolEvaluate[ "1 + 1\n2 + ", All, Method -> "Session", Line -> 1 ]
    ],
    KeyValuePattern @ {
        "String" -> _String? (StringStartsQ[ "ToExpression::sntxi:" ]),
        "Result" -> HoldCompleteForm @ $Failed
    },
    { ToExpression::sntxi },
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-SyntaxError"
]

VerificationTest[
    StringEndsQ[ as[ "String" ], "\n\nOut[1]= $Failed" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "AutoCorrectingInput-SyntaxError-NotEvaluated"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Local Evaluator*)

(* These tests launch a separate sandbox kernel, which isn't possible in every test environment: *)
VerificationTest[
    $localEvaluatorAvailable = MatchQ[
        Quiet @ WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Local" ],
        HoldCompleteForm[ 2 ]
    ],
    True|False,
    SameTest -> MatchQ,
    TestID   -> "LocalEvaluator-Available"
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "1 + 1\n2 + 2", "String", Method -> "Local" ],
        _String? (StringMatchQ[ "Out[" ~~ DigitCharacter.. ~~ "]= 2\n\nOut[" ~~ DigitCharacter.. ~~ "]= 4" ]),
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-MultipleInputs"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
            WolframLanguageToolEvaluate[ "Print[\"a\"]; 1/0", "String", Method -> "Local" ]
        ],
        _String? (StringMatchQ[
            "During evaluation of In[" ~~ DigitCharacter.. ~~ "]:= a\n" ~~
            "Power::infy: Infinite expression 1/0 encountered.\n\n" ~~
            "Out[" ~~ DigitCharacter.. ~~ "]= ComplexInfinity"
        ]),
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-PrintsAndMessages"
    ]
]

(* The cells are made in the evaluator kernel, as in a Session evaluation: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "1 + 1\nPrint[\"hello\"];\nFirst[{}]\nEcho[2 + 2]\n3 + 3", "Cells", Method -> "Local", Line -> 1 ],
        HoldCompleteForm @ {
            Cell[ BoxData[ "2" ], "Output", CellLabel -> "Out[1]=" ],
            Cell[ BoxData[ "\"hello\"" ], "Print", CellLabel -> "During evaluation of In[1]:=" ],
            Cell[
                BoxData @ TemplateBox[ { "First", "nofirst", _String, 2, 3, _Integer, _Integer, "Local" }, "MessageTemplate", BaseStyle -> "MSG" ],
                "Message",
                CellLabel -> "During evaluation of In[1]:="
            ],
            Cell[ BoxData @ RowBox @ { "First", "[", RowBox @ { "{", "}" }, "]" }, "Output", CellLabel -> "Out[3]=" ],
            Cell[ BoxData[ "4" ], "Echo" ],
            Cell[ BoxData[ "4" ], "Output", CellLabel -> "Out[4]=" ],
            Cell[ BoxData[ "6" ], "Output", CellLabel -> "Out[5]=" ]
        },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Cells"
    ]
]

(* The kernel says that the messages after a General::stop are printed too, but they make no cells: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        Cases[
            ReleaseHold @ WolframLanguageToolEvaluate[ "Do[1/0, 5]", "Cells", Method -> "Local", Line -> None ],
            Cell[ BoxData @ TemplateBox[ { symbol_, tag_, ___ }, ___ ], "Message", ___ ] :> symbol <> "::" <> tag
        ],
        { "Power::infy", "Power::infy", "Power::infy", "General::stop" },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Cells-Stop"
    ]
]

(* A message that is printed while $Messages is {} makes no cell, and a long argument of a message is shortened as in
   the front end: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        With[
            {
                cells = ReleaseHold @ WolframLanguageToolEvaluate[
                    "Block[{$Messages = {}}, 1/0]; Message[cellsTest::long, StringRepeat[\"a\", 500]]",
                    "Cells",
                    Method -> "Local",
                    Line   -> None
                ]
            },
            {
                Cases[ cells, Cell[ BoxData @ TemplateBox[ { symbol_, tag_, ___ }, ___ ], "Message", ___ ] :> symbol <> "::" <> tag ],
                Max[ StringLength /@ Cases[ cells, _String, Infinity ] ] < 400
            }
        ],
        { { "cellsTest::long" }, True },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Cells-Messages"
    ]
]

(* A message about a Quantity gives a hint to use natural language input: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "Quantity[1, \"Meters\"] + Quantity[1, \"Seconds\"]", "String", Method -> "Local" ],
        _String? (StringContainsQ[ "<hint>\nMessages involving Quantity were generated." ]),
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-NaturalLanguageHint"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "5\n% + 1", "Result", Method -> "Local" ],
        HoldCompleteForm[ 6 ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-PreviousOutput"
    ]
]

(* Folded code is unwrapped in the evaluator kernel, which doesn't have Chatbook's definitions: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "{1, <Iconize label='more'>2, 3</Iconize>}", "Result", Method -> "Local" ],
        HoldCompleteForm @ { 1, 2, 3 },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-FoldedCode"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "Length @ Range[10^6]", "Result", Method -> "Local", "MemoryConstraint" -> 10^6 ],
        HoldCompleteForm @ Failure[ "MemoryConstraintExceeded", _ ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-MemoryConstraint"
    ]
]

(* The evaluator kernel is still usable after exceeding the memory constraint: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "Length @ Range[10^6]", "Result", Method -> "Local" ],
        HoldCompleteForm[ 1000000 ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-MemoryConstraint-Recovered"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "localHistoryTest = 1\nInString[$Line - 1]", "Result", Method -> "Local" ],
        HoldCompleteForm[ "localHistoryTest = 1" ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-InputHistory"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[
            "\
BeginPackage[\"ChatbookTestPackage3`\"];
TestAddTwo[testArg_] := testArg + 2;
EndPackage[];
TestAddTwo[3]",
            "Result",
            Method -> "Local"
        ],
        HoldCompleteForm[ 5 ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Package"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        as = WolframLanguageToolEvaluate[ "1\n2", { "String", "Line" }, Method -> "Local" ],
        KeyValuePattern @ { "Line" -> _Integer },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        StringEndsQ[ as[ "String" ], "Out[" <> ToString[ as[ "Line" ] - 1 ] <> "]= 2" ],
        True,
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-LastOutput"
    ]
]

(* Evaluations can change the line number: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ HoldComplete @ WithCleanup[ Null, $Line-- ], "Line", Method -> "Local" ],
        as[ "Line" ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-Modified"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "3", "String", Method -> "Local" ],
        "Out[" <> ToString @ as[ "Line" ] <> "]= 3",
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-NextOutput"
    ]
]

(* An explicitly given line number is used by the evaluator kernel: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "1\n2", { "String", "Line" }, Method -> "Local", Line -> 50 ],
        <| "String" -> "Out[50]= 1\n\nOut[51]= 2", "Line" -> 52 |>,
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-Option"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "3", "String", Method -> "Local" ],
        "Out[52]= 3",
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-Option-Continued"
    ]
]

(* Held input records its output like any other input: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ HoldComplete[ 9 ], "Result", Method -> "Local" ];
        WolframLanguageToolEvaluate[ "% + 1", "Result", Method -> "Local" ],
        HoldCompleteForm[ 10 ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-HeldInput"
    ]
]

(* With "Line" -> None, an evaluation does not use a line number or record history: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        line = WolframLanguageToolEvaluate[ "7", "Line", Method -> "Local" ],
        _Integer,
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-None-Setup"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ HoldComplete[ 8 ], { "String", "Line" }, Method -> "Local", Line -> None ],
        <| "String" -> "8", "Line" -> line |>,
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-None"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "%", "String", Method -> "Local" ],
        "Out[" <> ToString @ line <> "]= 7",
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-LineNumbers-None-NoHistory"
    ]
]

(* Code is parsed using the evaluator kernel's context state rather than this kernel's (AgentTools#249): *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        contextState = WolframLanguageToolEvaluate[
            HoldComplete @ WithCleanup[
                { $Context, $ContextPath },
                $Context = "ChatbookTestSession`";
                $ContextPath = { "ChatbookTestSession`", "System`" }
            ],
            "Result",
            Method -> "Local",
            Line   -> None
        ],
        HoldCompleteForm @ { _String, { __String } },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Context-Set-GH#249"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        WolframLanguageToolEvaluate[ "sessionTestSymbol = 1;\nContext[sessionTestSymbol]", "Result", Method -> "Local" ],
        HoldCompleteForm[ "ChatbookTestSession`" ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Context-GH#249"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        Names[ "Global`sessionTestSymbol" ],
        { },
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Context-NoLocalSymbol-GH#249"
    ]
]

If[ $localEvaluatorAvailable,
    VerificationTest[
        Replace[
            contextState,
            HoldCompleteForm[ { context_, path_ } ] :> WolframLanguageToolEvaluate[
                HoldComplete[ $Context = context; $ContextPath = path ],
                "Result",
                Method -> "Local",
                Line   -> None
            ]
        ],
        HoldCompleteForm[ { __String } ],
        SameTest -> MatchQ,
        TestID   -> "LocalEvaluator-Context-Restore-GH#249"
    ]
]
