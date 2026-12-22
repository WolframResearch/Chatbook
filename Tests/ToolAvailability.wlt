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
    Needs[ "Wolfram`Chatbook`Tools`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadToolsContext"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FileReader Definitions*)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
VerificationTest[
    KeyExistsQ[ Wolfram`Chatbook`$DefaultTools, "FileReader" ],
    True,
    SameTest -> SameQ,
    TestID   -> "FileReader-DefaultToolDefinition"
]

VerificationTest[
    KeyExistsQ[ Wolfram`Chatbook`$ToolFunctions, "FileReader" ],
    True,
    SameTest -> SameQ,
    TestID   -> "FileReader-ToolFunctionMap"
]

VerificationTest[
    Wolfram`Chatbook`Tools`Private`$toolNameAliases[ "ReadFile" ],
    "FileReader",
    SameTest -> SameQ,
    TestID   -> "FileReader-Alias"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FileReader Version Gating*)
VerificationTest[
    Wolfram`Chatbook`$DefaultTools[ "FileReader" ][ "Data" ][ "Enabled" ],
    TrueQ @ ( $VersionNumber >= 15.1 ),
    SameTest -> SameQ,
    TestID   -> "FileReader-Enabled"
]

VerificationTest[
    Wolfram`Chatbook`$DefaultTools[ "FileReader" ][ "Data" ][ "Hidden" ],
    ! TrueQ @ ( $VersionNumber >= 15.1 ),
    SameTest -> SameQ,
    TestID   -> "FileReader-Hidden"
]

VerificationTest[
    MemberQ[ #[ "Name" ] & /@ Wolfram`Chatbook`ToolManager`Private`getFullToolList[ ], "file_reader" ],
    TrueQ @ ( $VersionNumber >= 15.1 ),
    SameTest -> SameQ,
    TestID   -> "FileReader-ToolManagerListing"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FileReader Tool Function*)
(* These tests require FormatUtilities`LLM`ReadFile (15.1+) and the ExampleData files that ship with documentation. *)
VerificationTest[
    If[ TrueQ[ $VersionNumber >= 15.1 ] && StringQ @ FindFile[ "ExampleData/50states.txt" ],
        Wolfram`Chatbook`Tools`Private`readFile @ <|
            "Path"             -> FindFile[ "ExampleData/50states.txt" ],
            "IncludePageImage" -> False,
            "DataOffset"       -> 1,
            "ElementIndex"     -> 1
        |>,
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | KeyValuePattern @ {
        "Result" -> _Association,
        "String" -> _String? (StringContainsQ[ #, "1: Alabama" ] && StringContainsQ[ #, "50: Wyoming" ] &)
    },
    SameTest -> MatchQ,
    TestID   -> "FileReader-ReadTextFile"
]

VerificationTest[
    If[ TrueQ[ $VersionNumber >= 15.1 ] && StringQ @ FindFile[ "ExampleData/50states.txt" ],
        Wolfram`Chatbook`Tools`Private`readFile @ <|
            "Path"       -> FindFile[ "ExampleData/50states.txt" ],
            "DataOffset" -> 48
        |>,
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | KeyValuePattern @ {
        "String" -> _String? (StringFreeQ[ #, "1: Alabama" ] && StringContainsQ[ #, "50: Wyoming" ] &)
    },
    SameTest -> MatchQ,
    TestID   -> "FileReader-DataOffset"
]

(* Optional parameters may be omitted entirely or arrive as empty strings/Missing (e.g. via the "Simple" tool method)
   and must not produce messages or change the result: *)
VerificationTest[
    If[ TrueQ[ $VersionNumber >= 15.1 ] && StringQ @ FindFile[ "ExampleData/50states.txt" ],
        Wolfram`Chatbook`Tools`Private`readFile @ <|
            "Path"             -> FindFile[ "ExampleData/50states.txt" ],
            "IncludePageImage" -> "",
            "DataOffset"       -> Missing[ "NoInput" ],
            "ElementIndex"     -> ""
        |>,
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | KeyValuePattern @ { "String" -> _String? (StringContainsQ[ "50: Wyoming" ]) },
    SameTest -> MatchQ,
    TestID   -> "FileReader-InvalidOptionalParameters"
]

(* The cell string budget can be Infinity, which must not break the byte budget passed to ReadFile: *)
VerificationTest[
    If[ TrueQ[ $VersionNumber >= 15.1 ] && StringQ @ FindFile[ "ExampleData/50states.txt" ],
        Block[ { Wolfram`Chatbook`Common`$initialCellStringBudget = Infinity },
            Wolfram`Chatbook`Tools`Private`readFile @ <| "Path" -> FindFile[ "ExampleData/50states.txt" ] |>
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | KeyValuePattern @ { "String" -> _String? (StringContainsQ[ "50: Wyoming" ]) },
    SameTest -> MatchQ,
    TestID   -> "FileReader-UnboundedBudget"
]

VerificationTest[
    If[ TrueQ[ $VersionNumber >= 15.1 ],
        Wolfram`Chatbook`Tools`Private`readFile @ <|
            "Path" -> FileNameJoin @ { $TemporaryDirectory, CreateUUID[ ] <> ".txt" }
        |>,
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | KeyValuePattern @ {
        "Result" -> _Failure,
        "String" -> _String? (StringStartsQ[ "Failure[" ])
    },
    SameTest -> MatchQ,
    TestID   -> "FileReader-MissingFile"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Removed Tools*)

(* Settings saved by older versions can still name the removed NotebookEditor and ShowChanges tools. They're dropped
   without a message: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
            Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
            Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
            Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
        },
        Map[
            Function[
                tools,
                Sort[ #[ "Data" ][ "CanonicalName" ] & /@ Wolfram`Chatbook`Common`withChatState[
                    Wolfram`Chatbook`Common`resolveAutoSettings[
                        <| Wolfram`Chatbook`Common`$defaultChatSettings, "Tools" -> tools |>
                    ][ "Tools" ]
                ] ]
            ],
            { { "NotebookEditor", "WolframAlpha" }, { "ShowChanges", "WolframAlpha" }, { "WolframAlpha" } }
        ]
    ],
    { names_, names_, names_ } /; MemberQ[ names, "WolframAlpha" ],
    SameTest -> MatchQ,
    TestID   -> "RemovedToolNames"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*NotebookReader*)
VerificationTest[
    KeyExistsQ[ Wolfram`Chatbook`$DefaultTools, "NotebookReader" ],
    True,
    SameTest -> SameQ,
    TestID   -> "NotebookReader-DefaultToolDefinition"
]

(* Only sidebar and Notebook Assistant window chats have a user notebook to read: *)
VerificationTest[
    Table[
        Block[ { Wolfram`Chatbook`$WorkspaceChat = workspace, Wolfram`Chatbook`$SidebarChat = sidebar },
            Wolfram`Chatbook`$DefaultTools[ "NotebookReader" ][ "Data" ][ "Enabled" ]
        ],
        { workspace, { True, False } },
        { sidebar, { True, False } }
    ],
    { { True, True }, { True, False } },
    SameTest -> SameQ,
    TestID   -> "NotebookReader-Enabled"
]

VerificationTest[
    {
        Wolfram`Chatbook`$DefaultTools[ "NotebookReader" ][ "Data" ][ "Hidden" ],
        MemberQ[ #[ "Name" ] & /@ Wolfram`Chatbook`ToolManager`Private`getFullToolList[ ], "notebook_reader" ]
    },
    { True, False },
    SameTest -> SameQ,
    TestID   -> "NotebookReader-Hidden"
]

(* Where the front end doesn't support the notebook tools, the tool is selected for the Notebook Assistant window and
   the sidebar, but not for chat notebooks, and not when notebook content is turned off (e.g. with the sidebar's
   "Ignore notebook content"). Where it supports them, ReadCells is selected instead (NotebookTools-OneReader). *)
VerificationTest[
    Map[
        Function[
            settings,
            Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = False &,
                    Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
                    Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
                    Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
                    Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
                },
                MemberQ[
                    #[ "Data" ][ "CanonicalName" ] & /@ Wolfram`Chatbook`Common`withChatState[
                        Wolfram`Chatbook`Common`resolveAutoSettings[
                            <| Wolfram`Chatbook`Common`$defaultChatSettings, settings |>
                        ][ "Tools" ]
                    ],
                    "NotebookReader"
                ]
            ]
        ],
        {
            Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings,
            <|
                Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings,
                "AllowSelectionContext" -> False
            |>,
            Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ],
            <| Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ], "AllowSelectionContext" -> False |>,
            <| |>
        }
    ],
    { True, False, True, False, False },
    SameTest -> SameQ,
    TestID   -> "NotebookReader-SelectedTools"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Tools*)

(* The number of notebook tools selected with the given settings, and the resolved "MaxToolResponses", where the
   front end does or doesn't support the tools. One that supports them here makes snapshots, so notebook editing is on
   by default (NotebookTools-NotebookEditing). Prompt cache optimization is off unless the settings turn it on, since
   it raises the automatic "MaxToolResponses" above 20: *)
VerificationTest[
    notebookToolSelection[ settings_Association, supported_ ] := Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = supported &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = False,
            Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
            Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
            Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
            Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
        },
        With[
            {
                resolved = Wolfram`Chatbook`Common`withChatState @ Wolfram`Chatbook`Common`resolveAutoSettings[
                    <| Wolfram`Chatbook`Common`$defaultChatSettings, "PromptCacheOptimization" -> False, settings |>
                ]
            },
            {
                Length @ Intersection[
                    #[ "Data" ][ "CanonicalName" ] & /@ resolved[ "Tools" ],
                    Keys @ Wolfram`Chatbook`Tools`NotebookTools`$notebookToolSpecs
                ],
                resolved[ "MaxToolResponses" ]
            }
        ]
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SelectionDefinitions"
]

(* The Notebook Assistant window and the sidebar have the 8 tools where the front end supports them, but not when
   notebook content is turned off, like NotebookReader. A chat that has them allows at least 20 tool responses, since
   one edit takes several calls: *)
VerificationTest[
    {
        notebookToolSelection[ Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, True ],
        notebookToolSelection[ Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, False ],
        notebookToolSelection[
            <| Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, "AllowSelectionContext" -> False |>,
            True
        ],
        notebookToolSelection[ Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ], True ],
        notebookToolSelection[
            <| Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ], "AllowSelectionContext" -> False |>,
            True
        ],
        notebookToolSelection[ <| |>, True ]
    },
    { { 8, 20 }, { 0, 5 }, { 0, 5 }, { 8, 20 }, { 0, 5 }, { 0, 5 } },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-SelectedTools"
]

(* Notebook editing is on by default, except where it is a preview (a front end without snapshots), and the user turns
   it on or off ("NotebookEditing", a checkbox on the Notebooks tab of the preferences). A chat without it has
   NotebookReader, like one where the tools aren't supported: *)
VerificationTest[
    Table[
        Block[
            {
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
                Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits    = preview,
                Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
                Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
                Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
                Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
            },
            Intersection[
                #[ "Data" ][ "CanonicalName" ] & /@ Wolfram`Chatbook`Common`withChatState[
                    Wolfram`Chatbook`Common`resolveAutoSettings[
                        <|
                            Wolfram`Chatbook`Common`$defaultChatSettings,
                            Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings,
                            "NotebookEditing" -> setting
                        |>
                    ][ "Tools" ]
                ],
                { "EditInCell", "NotebookReader", "ReadCells" }
            ]
        ],
        { preview, { False, True } },
        { setting, { Automatic, True, False } }
    ],
    {
        { { "EditInCell", "ReadCells" }, { "EditInCell", "ReadCells" }, { "NotebookReader" } },
        { { "NotebookReader" }, { "EditInCell", "ReadCells" }, { "NotebookReader" } }
    },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-NotebookEditing"
]

(* A larger "MaxToolResponses" is kept: *)
VerificationTest[
    notebookToolSelection[
        <| Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, "MaxToolResponses" -> 30 |>,
        True
    ],
    { 8, 30 },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-MaxToolResponses-Larger"
]

(* With prompt cache optimization, the Notebook Assistant window allows 25 tool responses, with or without the notebook
   tools: *)
VerificationTest[
    notebookToolSelection[
        <|
            Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings,
            "PromptCacheOptimization" -> True
        |>,
        #
    ] & /@ { True, False },
    { { 8, 25 }, { 0, 25 } },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-MaxToolResponses-PromptCache"
]

(* One reader per chat: the "Tools" setting of the Notebook Assistant window and the sidebar names NotebookReader and
   ReadCells. Where the front end supports the notebook tools, the chat gets ReadCells, which also reads the user's
   selection, and not NotebookReader. Where it doesn't, the chat gets NotebookReader as before. NotebookReader also
   stays in a chat whose own "Tools" setting leaves ReadCells out. *)
VerificationTest[
    Function[ { settings, supported },
        Block[
            {
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = supported &,
                Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = False,
                Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
                Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
                Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
                Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
            },
            {
                Intersection[ settings[ "Tools" ], { "NotebookReader", "ReadCells" } ],
                Intersection[
                    #[ "Data" ][ "CanonicalName" ] & /@ Wolfram`Chatbook`Common`withChatState[
                        Wolfram`Chatbook`Common`resolveAutoSettings[
                            <| Wolfram`Chatbook`Common`$defaultChatSettings, settings |>
                        ][ "Tools" ]
                    ],
                    { "NotebookReader", "ReadCells" }
                ]
            }
        ]
    ] @@@ {
        { Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, True },
        { Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, False },
        { Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ], True },
        { Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ], False },
        {
            <| Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, "Tools" -> { "NotebookReader", "EditInCell" } |>,
            True
        }
    },
    {
        { { "NotebookReader", "ReadCells" }, { "ReadCells" } },
        { { "NotebookReader", "ReadCells" }, { "NotebookReader" } },
        { { "NotebookReader", "ReadCells" }, { "ReadCells" } },
        { { "NotebookReader", "ReadCells" }, { "NotebookReader" } },
        { { "NotebookReader" }, { "NotebookReader" } }
    },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-OneReader"
]

(* A saved chat can have NotebookReader calls of the Simple tool method ("/nb_read"). The formatter recognizes them by
   the short names of the session's last chat ("ToolShortNames"), so a chat with the notebook tools keeps
   NotebookReader's short name, though it doesn't get the tool: after it, such a call is still shown as NotebookReader's
   and not as a failed tool call. *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = False,
            Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
            Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
            Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
            Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
        },
        {
            MemberQ[
                #[ "Data" ][ "CanonicalName" ] & /@ Wolfram`Chatbook`Common`withChatState[
                    Wolfram`Chatbook`Common`resolveAutoSettings[
                        <|
                            Wolfram`Chatbook`Common`$defaultChatSettings,
                            Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ]
                        |>
                    ][ "Tools" ]
                ],
                "NotebookReader"
            ],
            Block[ { Wolfram`Chatbook`Common`$simpleToolMethod = True },
                Replace[
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[
                        "/nb_read\n/exec\nRESULT\nThe user's notebook is empty.\nENDRESULT(nbr0001)"
                    ],
                    as_Association :> KeyTake[ as, { "Name", "Result" } ]
                ]
            ]
        }
    ],
    { False, <| "Name" -> "NotebookReader", "Result" -> "The user's notebook is empty." |> },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-OneReader-SavedReaderCalls"
]

(* A chat that has any of the tools gets its notebook context in the cell syntax (notebookToolsSelectedQ): the
   Notebook Assistant where the front end supports the tools, also with only some of them, and no other chat *)
VerificationTest[
    Function[ { settings, supported },
        Block[
            {
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = supported &,
                Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = False,
                Wolfram`Chatbook`$ChatHandlerData       = Wolfram`Chatbook`$ChatHandlerData,
                Wolfram`Chatbook`Common`$lastCellObject = Wolfram`Chatbook`Common`$lastCellObject,
                Wolfram`Chatbook`Common`$lastTask       = Wolfram`Chatbook`Common`$lastTask,
                Wolfram`Chatbook`Common`$tokenBudgetLog = Wolfram`Chatbook`Common`$tokenBudgetLog
            },
            Wolfram`Chatbook`Common`withChatState[
                Wolfram`Chatbook`Common`resolveAutoSettings[ <| Wolfram`Chatbook`Common`$defaultChatSettings, settings |> ];
                Wolfram`Chatbook`Common`notebookToolsSelectedQ[ ]
            ]
        ]
    ] @@@ {
        { Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, True },
        { Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, False },
        { <| Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings, "Tools" -> { "NotebookReader", "ReadCells" } |>, True },
        { <| |>, True }
    },
    { True, False, True, False },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-SelectedQ"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Installed Tools Cache*)

(* The installed tools are built once for the installed resource data, and rebuilt when tools are installed or
   uninstalled. Installed tools are copied from the user's directory into a temporary one, so they aren't changed: *)
VerificationTest[
    Module[ { ri, tmp, files, dir, first, again, name, afterUninstall },
        ri    = "Wolfram`Chatbook`ResourceInstaller`Private`";
        files = FileNames[ "*.mx", Symbol[ ri <> "resourceTypeDirectory" ][ "LLMTool" ] ];
        tmp   = CreateDirectory[ ];
        WithCleanup[
            Block[ { Wolfram`Chatbook`ResourceInstaller`$ResourceInstallationDirectory = tmp },
                Symbol[ ri <> "invalidateCache" ][ "LLMTool" ];
                dir = Symbol[ ri <> "resourceTypeDirectory" ][ "LLMTool" ];
                CopyFile[ #, FileNameJoin @ { dir, FileNameTake @ # } ] & /@ Take[ files, UpTo[ 2 ] ];
                Symbol[ ri <> "invalidateCache" ][ "LLMTool" ];
                first = Wolfram`Chatbook`$InstalledTools;
                again = Wolfram`Chatbook`$InstalledTools;
                name  = Lookup[ First[ Values @ Wolfram`Chatbook`ResourceInstaller`GetInstalledResourceData[ "LLMTool" ], <| |> ], "Name" ];
                If[ StringQ @ name, Wolfram`Chatbook`ResourceInstaller`ResourceUninstall[ "LLMTool", name ] ];
                afterUninstall = Wolfram`Chatbook`$InstalledTools;
                {
                    Length @ first === Length @ Take[ files, UpTo[ 2 ] ],
                    first === again,
                    Length @ afterUninstall === Max[ Length @ first - 1, 0 ]
                }
            ],
            DeleteDirectory[ tmp, DeleteContents -> True ];
            Symbol[ ri <> "invalidateCache" ][ "LLMTool" ]
        ]
    ],
    { True, True, True },
    SameTest -> SameQ,
    TestID   -> "InstalledTools-Cache-Refreshes"
]

(* A cached lookup doesn't rebuild the tools (which takes about 0.3 s with many installed tools): *)
VerificationTest[
    Wolfram`Chatbook`$InstalledTools;
    First @ AbsoluteTiming @ Do[ Wolfram`Chatbook`$AvailableTools, 10 ] < 1,
    True,
    SameTest -> SameQ,
    TestID   -> "InstalledTools-Cached-Lookup"
]
(* :!CodeAnalysis::EndBlock:: *)
