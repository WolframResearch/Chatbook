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

VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-LoadACPContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
(* :!CodeAnalysis::Disable::NoSurroundingCatch:: *)

(* Tests for the MCP server of the notebook tools (ACP/MCP.wl; see docs/acp-window.md, "MCP server"): the setting, the
   OpenCode permission rules, the "mcpServers" parameter, the connections' tokens and their revocation, the queue of tool
   calls and its drain, the tools (the Notebook Assistant's, resolved once per server start) and the state of a call,
   showing the tools' edits, the hidden pump notebook, the server, and an agent that calls the server.
   The pure tests and the queue tests (with made-up calls) always run. The server tests need an AgentTools paclet with
   StartMCPSocketServer: for development, AGENTTOOLS_DIRECTORY (default ~/AgentTools, if it exists) points to an AgentTools
   checkout; without one (CI) they give Missing["TestSkipped"]. The agent tests also need ACPLink and python3: they run
   the mock agent in Data/ACP/MockAgent (a copy of ACPLink's), whose mcp_request steps call the server the way OpenCode
   does, headlessly (fake NotebookObjects), and so does the drain: the pump drains the queue (also under UsingFrontEnd,
   whose pump tasks see $FrontEnd === Null), and list_notebooks lists nothing there (the notebook tools need a front end
   that makes snapshots: ifMCP and ifMCPAgent offer them anyway). The pump notebook test needs a front end
   (UsingFrontEnd) and never fires the button. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* CI runs every test file in one kernel and one context: these helpers are only defined here *)
    ClearAll[
        fakeInfo, ifMCP, ifMCPAgent, mcpAfterLastLog, mcpBodyResult, mcpConnect, mcpDebugLog, mcpEvents, mcpHTTP,
        mcpLastLog, mcpLogSince, mcpNewLog, mcpRecords, mcpRequestsIn, mcpResponses, mcpServersOf, mcpStartTurn,
        mcpTokenOf, mcpTokensOf, mcpToolNames, mcpWait, mcpWindow, mcpWriteScenario, withMCPState
    ];

    $acpLogStart = AbsoluteTime[ ]; (* see ACPMCP-DebugLog *)
    $mcpSavedAssumeOpen   = $acpAssumeWindowsOpen;
    $mcpSavedLLMKit       = $acpLLMKitEnabled;
    $acpAssumeWindowsOpen = True;
    $acpLLMKitEnabled     = False;
    (* The first connect of a window whose server runs would warm up the documentation catalogs, a main link job of
       seconds that the agent tests' tool calls would wait for (see the ACPMCP-Documentation tests): not in these tests *)
    $mcpSavedDocumentationState = Wolfram`Chatbook`ACP`MCP`Private`$documentationState;
    Wolfram`Chatbook`ACP`MCP`Private`$documentationState = False;

    (* The development copies of AgentTools and ACPLink (the environment is restored by ACPMCP-Cleanup) *)
    $mcpSetAgentToolsEnv = False;
    If[ ! StringQ @ Environment[ "AGENTTOOLS_DIRECTORY" ] && FileExistsQ @ FileNameJoin @ { $HomeDirectory, "AgentTools", "PacletInfo.wl" },
        SetEnvironment[ "AGENTTOOLS_DIRECTORY" -> FileNameJoin @ { $HomeDirectory, "AgentTools" } ];
        $mcpSetAgentToolsEnv = True
    ];
    $mcpSetACPLinkEnv = False;
    If[ ! StringQ @ Environment[ "ACPLINK_DIRECTORY" ] && DirectoryQ @ FileNameJoin @ { $HomeDirectory, "ACPLink", "ACPLink" },
        SetEnvironment[ "ACPLINK_DIRECTORY" -> FileNameJoin @ { $HomeDirectory, "ACPLink", "ACPLink" } ];
        $mcpSetACPLinkEnv = True
    ];

    $mcpPython = SelectFirst[
        { Environment[ "ACPLINK_TEST_PYTHON" ], "/usr/bin/python3", "/usr/local/bin/python3", "/opt/homebrew/bin/python3" },
        StringQ[ # ] && FileExistsQ[ # ] && ! DirectoryQ[ # ] &,
        None
    ];
    $mcpMockScript = FileNameJoin @ { DirectoryName @ $TestFileName, "Data", "ACP", "MockAgent", "mock_acp_agent.py" };
    (* Whether AgentTools was on $ContextPath before Chatbook loaded it (by the user or the host; see ACPMCP-AgentTools) *)
    $mcpAgentToolsOnPath0 = MemberQ[ $ContextPath, "Wolfram`AgentTools`" ];
    $mcpTestsQ      = TrueQ @ acpMCPAvailableQ[ ];
    $mcpAgentTestsQ = TrueQ[ $mcpTestsQ && StringQ @ $mcpPython && FileExistsQ @ $mcpMockScript && acpLinkAvailableQ[ ] && acpLoadACPLink[ ] === True ];
    $mcpFrontEndQ   = TrueQ @ Quiet @ MatchQ[ UsingFrontEnd @ $FrontEnd, _FrontEndObject ];

    (* The server and agent tests let the pump drain the queue, also in a notebook front end's kernel, whose pump would
       fire the queued button instead: its evaluation would wait for the test's own (main link) evaluation to end. A
       server that they start offers the notebook tools, which it otherwise only does with a front end (one that makes
       snapshots, or with the preview of notebook editing turned on). The Block encloses the tests' waits, so the pump's tasks see it. *)
    ifMCP // Attributes = { HoldFirst };
    ifMCP[ eval_ ] := If[ TrueQ @ $mcpTestsQ,
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ           = False &,
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
                Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = False &
            },
            mcpAfterLastLog[ ];
            eval
        ],
        Missing[ "TestSkipped" ]
    ];
    ifMCPAgent // Attributes = { HoldFirst };
    ifMCPAgent[ eval_ ] := If[ TrueQ @ $mcpAgentTestsQ,
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ           = False &,
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
                Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = False &
            },
            mcpAfterLastLog[ ];
            eval
        ],
        Missing[ "TestSkipped" ]
    ];

    (* The machine names of the tools that a server offers with the notebook tools (file_reader only from 15.1 on; never
       web_fetcher: see ACPMCP-ToolState-Resolve) *)
    $mcpToolNames = {
        "close_notebook", "create_notebook", "documentation_lookup", "documentation_searcher", "edit_in_cell",
        "get_outline", "list_notebooks", "open_notebook", "read_cells", "search_notebook", "wolfram_alpha",
        "wolfram_language_evaluator", "write_cells"
    };
    mcpToolNames[ names_List ] := Sort @ DeleteCases[ names, "file_reader" ];

    (* Waiting with Pause lets scheduled tasks (the pump, ACPLink's reader, the server's handler) run: *)
    mcpWait // Attributes = { HoldFirst };
    mcpWait[ cond_, timeout_: 15 ] := Module[ { deadline = AbsoluteTime[ ] + timeout },
        While[ ! TrueQ @ cond && AbsoluteTime[ ] < deadline, Pause[ 0.05 ] ];
        TrueQ @ cond
    ];

    $mcpScratch     = CreateDirectory[ ];
    (* The agents' configuration of the tests (none), not the developer's: a configured command line of OpenCode
       decides whether it gets the server (ACPMCP-EnabledQ). Restored by ACPMCP-Cleanup. *)
    $mcpSavedAgentsFile = $acpAgentsFile;
    $acpAgentsFile      = FileNameJoin @ { $mcpScratch, "Agents.wl" };
    $mcpScenarioDir = CreateDirectory @ FileNameJoin @ { $mcpScratch, "scenarios" };
    $mcpProject     = ExpandFileName @ CreateDirectory @ FileNameJoin @ { $mcpScratch, "project" };

    (* Made-up windows: the record UI.wl registers *)
    $mcpWindows = { };
    mcpWindow[ settings_Association, rules___Rule ] := With[
        { nbo = NotebookObject[ "acp-mcp-test-" <> ToString[ Length @ $mcpWindows + 1 ] ] },
        AppendTo[ $mcpWindows, nbo ];
        acpWindowUpdate[
            nbo,
            <| #, Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ nbo, $mcpProject, "MockMCPAgent", settings ], rules |> &
        ];
        nbo
    ];
    $mcpHTTPCapabilities = <| "loadSession" -> True, "mcpCapabilities" -> <| "http" -> True, "sse" -> False |> |>;
    $mcpRemoteSettings   = <| "SSHSettings" -> Wolfram`Chatbook`Common`acpSSHSettings[ "testhost" ] |>;

    (* The tests of parameters, tokens and the queue use a made-up server record, their own windows, tokens and queue,
       and the pump drains the queue (no pump notebook). The server's housekeeping state is theirs too, so that the
       pump's housekeeping, which sees the Blocked values while a test waits, neither stops the made-up server nor
       counts file descriptors meanwhile. A test (also one of ifMCP and ifMCPAgent) starts once the clock has moved
       past the last debug log entry: the clock ticks every few milliseconds on Windows, so an entry of the test before
       could otherwise have the time of the test's own start, and show up in its mcpLogSince. *)
    $mcpFakeServer = <| "Object" -> None, "URL" -> "http://127.0.0.1:1234/mcp", "Port" -> 1234, "StartedAt" -> 0 |>;
    withMCPState // Attributes = { HoldFirst };
    withMCPState[ eval_ ] := Block[
        {
            Wolfram`Chatbook`ACP`Common`$acpWindows             = <| |>,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpServer         = $mcpFakeServer,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens         = <| |>,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue          = { },
            Wolfram`Chatbook`ACP`MCP`Private`$mcpResponders     = <| |>,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs           = { },
            Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining       = False,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpLastKick       = 0,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpEvaluator      = None,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince      = None,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpLastFdCheck    = AbsoluteTime[ ],
            Wolfram`Chatbook`ACP`MCP`Private`$mcpFdLimitReached = False,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpWindowChats    = <| |>,
            Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ = False &
        },
        mcpAfterLastLog[ ];
        eval
    ];
    mcpAfterLastLog[ ] := With[ { last = Max[ 0, Lookup[ mcpDebugLog[ ], "Time" ] ] },
        While[ AbsoluteTime[ ] <= last, Pause[ 0.001 ] ]
    ];

    (* Made-up deferred calls, as AgentTools hands them to the evaluation function: the evaluation records the tool's
       name in $mcpRuns and gives the name, and the response function records { name, value } in $mcpResults and gives
       the response. Like AgentTools' own, the response and Reject functions hold the bearer token, a call is no longer
       active once it was answered (unless the response function failed) or rejected, and then the functions do
       nothing. *)
    $mcpRuns    = { };
    $mcpResults = { };
    $mcpRejects = { };
    $mcpOKResponse = <| "jsonrpc" -> "2.0", "id" -> 1, "result" -> <| "content" -> { }, "isError" -> False |> |>;
    fakeInfo[ name_String, token_ ] := fakeInfo[ name, token, $mcpOKResponse, True ];
    fakeInfo[ name_String, token_, response_ ] := fakeInfo[ name, token, response, True ];
    fakeInfo[ name_String, token_, response_, active_ ] := Module[ { open = active }, With[ { secrets = { token } }, <|
        "EvaluationExpression" -> HoldCompleteForm[ AppendTo[ $mcpRuns, name ]; name ],
        "ResponseFunction"     -> Function[
            secrets;
            If[ open, AppendTo[ $mcpResults, { name, # } ]; If[ ! FailureQ @ response, open = False ]; response, Null ]
        ],
        "Method"               -> "tools/call",
        "Name"                 -> name,
        "Arguments"            -> <| |>,
        "RequestID"            -> 1,
        "Token"                -> token,
        "ReceivedAt"           -> AbsoluteTime[ ],
        "Reject"               -> Function[ secrets; If[ open, AppendTo[ $mcpRejects, { name, # } ]; open = False ]; Null ],
        "ActiveQ"              -> Function[ open ]
    |> ] ];

    (* Debug log entries since a time *)
    mcpLogSince[ t0_, where_String ] := Cases[
        Internal`BagPart[ $acpDebugLog, All ],
        KeyValuePattern @ { "Time" -> t_ /; t >= t0, "Where" -> where, "Data" -> d_ } :> d
    ];
    mcpDebugLog[ ] := Internal`BagPart[ $acpDebugLog, All ];

    (* A plain HTTP client of the server *)
    mcpHTTP[ body_Association, headers_List ] := URLRead[
        HTTPRequest[
            acpMCPServer[ ][ "URL" ],
            <|
                "Method"  -> "POST",
                "Headers" -> Join[ { "Accept" -> "application/json, text/event-stream", "Content-Type" -> "application/json" }, headers ],
                "Body"    -> Developer`WriteRawJSONString @ body
            |>
        ],
        TimeConstraint -> 30
    ];
    mcpHTTP[ body_Association, token_String ] := mcpHTTP[ body, { "Authorization" -> "Bearer " <> token } ];
    (* The JSON-RPC result of an answer: JSON, or the message event of an event stream (a deferred call) *)
    mcpBodyResult[ body_String ] := Lookup[
        If[ StringStartsQ[ body, "{" ],
            Developer`ReadRawJSONString @ body,
            First[ StringCases[ body, "data: " ~~ json: Shortest[ __ ] ~~ "\n" :> Developer`ReadRawJSONString @ json ], <| |> ]
        ],
        "result"
    ];

    (* The mock agent, with its own wire log per connection; scenarios are read from $mcpScenarioDir first *)
    $mcpMockLogs = { };
    $mcpProcessScenario = None;
    mcpNewLog[ ] := With[ { file = FileNameJoin @ { $mcpScratch, "mock-" <> ToString[ Length @ $mcpMockLogs + 1 ] <> ".log" } },
        AppendTo[ $mcpMockLogs, file ];
        file
    ];
    $acpAgents[ "MockMCPAgent" ] = <|
        "Name"        -> "MockMCPAgent",
        "Executable"  -> $mcpPython,
        "Arguments"   :> Join[
            { $mcpMockScript, "--log", mcpNewLog[ ], "--scenario-dir", $mcpScenarioDir, "--idle-timeout", "120", "--max-lifetime", "600" },
            If[ StringQ @ $mcpProcessScenario, { "--scenario", $mcpProcessScenario }, { } ]
        ],
        "Environment" -> Inherited
    |>;
    mcpWriteScenario[ name_String, scenario_Association ] := Export[ FileNameJoin @ { $mcpScenarioDir, name <> ".json" }, scenario, "RawJSON" ];
    mcpLastLog[ ] := Last[ $mcpMockLogs, None ];
    $mcpSavedPersisted = AssociationMap[
        acpPersistedSetting,
        { { "LastProjectDirectory" }, { "AgentProjectDirectories", "MockMCPAgent" }, { "LastModel", "MockMCPAgent" }, { "LastEffort", "MockMCPAgent" } }
    ];

    (* One read of the wire log's current contents (an unterminated last line is left for later) *)
    mcpRecords[ file_String ] := Module[ { bytes = Quiet @ ReadByteArray @ file, text, lines },
        text  = If[ ByteArrayQ @ bytes, ByteArrayToString[ bytes, "UTF-8" ], "" ];
        lines = StringSplit[ text, "\n" ];
        If[ lines =!= { } && ! StringEndsQ[ text, "\n" ], lines = Most @ lines ];
        Select[ Quiet[ Developer`ReadRawJSONString /@ lines ], AssociationQ ]
    ];
    mcpRequestsIn[ file_String, method_String ] := Cases[
        mcpRecords @ file,
        KeyValuePattern @ { "dir" -> "in", "msg" -> m: KeyValuePattern @ { "method" -> method, "id" -> _ } } :> m
    ];
    mcpEvents[ file_String, name_String ] := Cases[ mcpRecords @ file, r: KeyValuePattern @ { "dir" -> "event", "event" -> name } :> r ];
    (* The mcp_response events of the mock's mcp_request steps, by their "as" *)
    mcpResponses[ file_String ] := Association @ Cases[
        mcpEvents[ file, "mcp_response" ],
        r: KeyValuePattern[ "as" -> as_String ] :> as -> r
    ];
    (* The "mcpServers" of a session request, and the bearer token of its entry *)
    mcpServersOf[ file_String, method_String ] := Lookup[ Lookup[ mcpRequestsIn[ file, method ], "params" ], "mcpServers" ];
    mcpTokenOf[ servers_ ] := Replace[
        servers,
        { { KeyValuePattern[ "headers" -> { KeyValuePattern[ "value" -> v_String ] } ] } :> StringDelete[ v, StartOfString ~~ "Bearer " ], _ -> None }
    ];
    mcpTokensOf[ nbo_ ] := Keys @ Select[ Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens, #[ "Window" ] === nbo & ];

    mcpConnect[ nbo_ ] := (acpEnsureConnected @ nbo; mcpWait[ acpWindowGet[ nbo, "Status" ] === "Ready" ]);

    (* The kernel-side part of UI.wl's acpStartTurn (no cells) *)
    mcpStartTurn[ nbo_, prompt_String ] := Module[ { id = "acp-mcp-turn-" <> CreateUUID[ ] },
        acpTurnCreate @ acpNewTurn @ <|
            "ID"        -> id,
            "Notebook"  -> nbo,
            "SessionID" -> acpWindowGet[ nbo, "SessionID" ],
            "Prompt"    -> prompt,
            "StartTime" -> AbsoluteTime[ ]
        |>;
        acpWindowUpdate[ nbo, <| #, "Status" -> "Running", "CurrentTurn" -> id |> & ];
        acpSendPrompt[ nbo, id ];
        id
    ];

    (* A thrown value that the queue tests use on purpose (its "Uncaught" entry is expected, see ACPMCP-DebugLog) *)
    $mcpTestThrow = "acp-mcp-test-throw";

    $mcpEntryPattern = KeyValuePattern @ {
        "type"    -> "http",
        "name"    -> "WolframFrontend",
        "url"     -> _String? (StringMatchQ[ "http://127.0.0.1:" ~~ DigitCharacter.. ~~ "/mcp" ]),
        "headers" -> { KeyValuePattern @ { "name" -> "Authorization", "value" -> _String? (StringMatchQ[ RegularExpression[ "Bearer [0-9a-f]{64}" ] ]) } }
    };
    Null,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Settings and Permissions*)

(* "ACPMCPServer": True offers the server and False doesn't; Automatic offers it to every agent but OpenCode, and to
   OpenCode when Chatbook starts its own program (which gets OPENCODE_CONFIG_CONTENT with its "ask" rules): the
   registry's command line, a program, or a command line whose program has the name of the agent's *)
VerificationTest[
    {
        acpMCPEnabledQ[ "OpenCode", # ] & /@ {
            <| |>,
            <| "ACPMCPServer" -> True |>,
            <| "ACPMCPServer" -> Automatic |>,
            <| "ACPMCPServer" -> False |>,
            None
        },
        acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> # |> ] & /@ {
            "/opt/agents/run-opencode",
            File[ "/opt/agents/run-opencode" ],
            { "/usr/local/bin/opencode", "acp", "--print-logs" },
            { File[ "~/.opencode/bin/opencode" ], "acp" },
            { "opencode.cmd", "acp" }
        },
        acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> # |> ] & /@ {
            { "docker", "run", "-i", "--network=host", "oc-image", "opencode", "acp" },
            { "/usr/bin/env", "-i", "opencode", "acp" },
            { "ssh", "-R", "41234:127.0.0.1:41234", "devbox", "opencode", "acp" },
            { "/opt/agents/opencode-wrapper.sh" }
        },
        {
            acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> { "docker", "run", "oc" }, "ACPMCPServer" -> True |> ],
            acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> { "docker", "run", "oc" }, "ACPMCPServer" -> Automatic |> ],
            acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> { "/usr/local/bin/opencode", "acp" }, "ACPMCPServer" -> False |> ]
        },
        (* other agents (here one that is not in the registry): always *)
        { acpMCPEnabledQ[ "NoSuchAgent", <| |> ], acpMCPEnabledQ[ "NoSuchAgent", <| "ACPAgentCommandLine" -> { "opencode", "acp" } |> ] }
    },
    {
        { True, True, True, False, True },
        { True, True, True, True, True },
        { False, False, False, False },
        { True, False, False },
        { True, True }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-EnabledQ"
]

(* OpenCode asks before the evaluator (not before the edit tools, whose edits the user reviews afterwards): its
   permission names are <server>_<tool>, with characters outside [a-zA-Z0-9_-] replaced by "_" *)
VerificationTest[
    {
        $acpMCPServerName,
        acpMCPToolPermissions[ ],
        Wolfram`Chatbook`ACP`MCP`Private`openCodeActionName[ "My server.v2", "a/b tool" ],
        Developer`ReadRawJSONString[ acpOpenCodeConfigJSON[ ] ][ "permission" ]
    },
    {
        "WolframFrontend",
        <| "WolframFrontend_wolfram_language_evaluator" -> "ask" |>,
        "My_server_v2_a_b_tool",
        <|
            "edit"                                       -> "ask",
            "bash"                                       -> "ask",
            "WolframFrontend_wolfram_language_evaluator" -> "ask"
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolPermissions"
]

(* The tools that OpenCode asks about and the edit tools are tools of Chatbook's (by the machine names that the server
   offers), and the edit tools are not among the tools that OpenCode asks about *)
VerificationTest[
    {
        Complement[ Join[ $acpMCPAskTools, $acpNotebookEditTools ], #[ "Name" ] & /@ Values @ $DefaultTools ],
        Intersection[ $acpNotebookEditTools, $acpMCPAskTools ]
    },
    { { }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolPermissions-EditTools"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Session Parameters*)

(* The entry of a local window whose agent supports HTTP MCP servers, with the bearer token of the window's connection;
   http may be true or an object *)
VerificationTest[
    withMCPState @ Module[ { w1, w2, t1, t2, hide },
        w1   = mcpWindow[ <| |>, "Connection" -> "conn-a", "Capabilities" -> $mcpHTTPCapabilities ];
        w2   = mcpWindow[ <| |>, "Connection" -> "conn-b", "Capabilities" -> <| "mcpCapabilities" -> <| "http" -> <| |> |> |> ];
        t1   = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w1, "conn-a" ];
        t2   = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w2, "conn-b" ];
        (* the values of an Association are not evaluated again after a replacement: the condition evaluates them *)
        hide = ReplaceAll[ #, s_String :> With[ { r = StringReplace[ s, { t1 -> "<t1>", t2 -> "<t2>" } ] }, r /; True ] ] &;
        {
            StringMatchQ[ { t1, t2 }, RegularExpression[ "[0-9a-f]{64}" ] ],
            t1 =!= t2,
            hide @ acpMCPServersParam @ w1,
            hide @ acpMCPServersParam @ acpWindowGet @ w2,
            acpMCPServersParam @ acpWindowGet @ w1 === acpMCPServersParam @ w1
        }
    ],
    {
        { True, True },
        True,
        {
            <|
                "type"    -> "http",
                "name"    -> "WolframFrontend",
                "url"     -> "http://127.0.0.1:1234/mcp",
                "headers" -> { <| "name" -> "Authorization", "value" -> "Bearer <t1>" |> }
            |>
        },
        { KeyValuePattern[ "headers" -> { <| "name" -> "Authorization", "value" -> "Bearer <t2>" |> } ] },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ServersParam-Entry"
]

(* No entry: the agent does not support HTTP MCP servers (or did not say), a remote window (its agent can't reach this
   computer's 127.0.0.1), the setting is off, there is no server, or the window's connection has no token *)
VerificationTest[
    withMCPState @ Module[ { windows },
        windows = {
            mcpWindow[ <| |>, "Connection" -> "c1", "Capabilities" -> <| "mcpCapabilities" -> <| "http" -> False, "sse" -> True |> |> ],
            mcpWindow[ <| |>, "Connection" -> "c2", "Capabilities" -> <| "loadSession" -> True |> ],
            mcpWindow[ <| |>, "Connection" -> "c3", "Capabilities" -> None ],
            mcpWindow[ $mcpRemoteSettings, "Connection" -> "c4", "Capabilities" -> $mcpHTTPCapabilities ],
            mcpWindow[ <| "ACPMCPServer" -> False |>, "Connection" -> "c5", "Capabilities" -> $mcpHTTPCapabilities ]
        };
        MapThread[ Wolfram`Chatbook`ACP`MCP`Private`issueToken, { windows, { "c1", "c2", "c3", "c4", "c5" } } ];
        {
            acpMCPServersParam /@ windows,
            (* the window's connection has no token: none was issued, or it was issued for an earlier connection *)
            acpMCPServersParam @ mcpWindow[ <| |>, "Connection" -> "c6", "Capabilities" -> $mcpHTTPCapabilities ],
            acpMCPServersParam @ mcpWindow[ <| |>, "Connection" -> None, "Capabilities" -> $mcpHTTPCapabilities ],
            Module[ { w = mcpWindow[ <| |>, "Connection" -> "c7", "Capabilities" -> $mcpHTTPCapabilities ] },
                Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "c7" ];
                acpWindowSet[ w, "Connection", "c8" ];
                acpMCPServersParam @ w
            ],
            (* no server *)
            Module[ { w = mcpWindow[ <| |>, "Connection" -> "c9", "Capabilities" -> $mcpHTTPCapabilities ] },
                Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "c9" ];
                { Length @ acpMCPServersParam @ w, Block[ { Wolfram`Chatbook`ACP`MCP`Private`$mcpServer = None }, acpMCPServersParam @ w ] }
            ],
            acpMCPServersParam @ NotebookObject[ "acp-mcp-no-such-window" ],
            acpMCPServersParam @ Missing[ "NotFound" ]
        }
    ],
    { { { }, { }, { }, { }, { } }, { }, { }, { }, { 1, { } }, { }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ServersParam-None"
]

(* A command line that runs another program than the agent's (here env, which could drop OPENCODE_CONFIG_CONTENT and
   so the "ask" rules of the edit tools) gets the server only with "ACPMCPServer" -> True; no token is issued without
   it *)
VerificationTest[
    withMCPState @ Module[ { env, auto, explicit },
        env      = { "/usr/bin/env", "-i", "opencode", "acp" };
        auto     = mcpWindow[ <| "ACPAgentCommandLine" -> env |>, "Agent" -> "OpenCode", "Connection" -> "cl-1", "Capabilities" -> $mcpHTTPCapabilities ];
        explicit = mcpWindow[
            <| "ACPAgentCommandLine" -> env, "ACPMCPServer" -> True |>,
            "Agent"        -> "OpenCode",
            "Connection"   -> "cl-2",
            "Capabilities" -> $mcpHTTPCapabilities
        ];
        {
            acpMCPConnectionStarted[ auto, "cl-1" ],
            acpMCPServersParam @ auto,
            StringQ @ acpMCPConnectionStarted[ explicit, "cl-2" ],
            acpMCPServersParam @ explicit
        }
    ],
    { None, { }, True, { $mcpEntryPattern } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ServersParam-CommandLine"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tokens*)

(* A connection of a local window with the setting on gets a token when there is a server; tokens are random *)
VerificationTest[
    withMCPState @ Module[ { local, remote, off, tokens },
        local  = mcpWindow[ <| |>, "Connection" -> "conn-1" ];
        remote = mcpWindow[ $mcpRemoteSettings, "Connection" -> "conn-2" ];
        off    = mcpWindow[ <| "ACPMCPServer" -> False |>, "Connection" -> "conn-3" ];
        tokens = {
            acpMCPConnectionStarted[ local, "conn-1" ],
            acpMCPConnectionStarted[ remote, "conn-2" ],
            acpMCPConnectionStarted[ off, "conn-3" ],
            Block[ { Wolfram`Chatbook`ACP`MCP`Private`$mcpServer = None }, acpMCPConnectionStarted[ local, "conn-1" ] ]
        };
        {
            StringMatchQ[ First @ tokens, RegularExpression[ "[0-9a-f]{64}" ] ],
            Rest @ tokens,
            acpMCPAuthorizedQ @ First @ tokens,
            Length @ Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens,
            Length @ DeleteDuplicates @ Table[ Wolfram`Chatbook`ACP`MCP`Private`newToken[ ], 20 ]
        }
    ],
    { True, { None, None, None }, True, 1, 20 },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Token-Issue"
]

(* Only a valid token's connection is authorized; the handler also calls the function with None (no header) *)
VerificationTest[
    withMCPState[ acpMCPAuthorizedQ /@ { None, "", "abc", 42, Missing[ ] } ],
    { False, False, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Token-Unknown"
]

(* Every way a connection ends revokes its token: another connection, a failed connection (connectionFailedRecord),
   a disconnect, a forgotten window record (the agent's exit is tested with the mock agent below); housekeeping forgets
   revoked tokens and keeps valid ones *)
VerificationTest[
    withMCPState @ Module[ { windows, tokens, before, after },
        windows = Table[ mcpWindow[ <| |>, "Connection" -> "conn-" <> ToString @ i ], { i, 5 } ];
        tokens  = MapIndexed[ Wolfram`Chatbook`ACP`MCP`Private`issueToken[ #1, "conn-" <> ToString @ First @ #2 ] &, windows ];
        before  = acpMCPAuthorizedQ /@ tokens;
        acpWindowSet[ windows[[ 1 ]], "Connection", "conn-other" ];
        acpWindowUpdate[ windows[[ 2 ]], Wolfram`Chatbook`ACP`Connection`Private`connectionFailedRecord[ #, <| "Code" -> "Test" |> ] & ];
        acpDisconnect[ windows[[ 3 ]], "Test" ];
        Wolfram`Chatbook`ACP`UI`Private`acpForgetWindow @ windows[[ 4 ]];
        after = acpMCPAuthorizedQ /@ tokens;
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        {
            before,
            after,
            Keys @ Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens === { tokens[[ 5 ]] },
            acpWindowGet[ windows[[ 3 ]], "Connection" ]
        }
    ],
    { { True, True, True, True, True }, { False, False, False, False, True }, True, None },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Token-Revoked"
]

(* Turning "ACPMCPServer" off revokes the connection's token at once (the window only reconnects after a running turn):
   the handler answers 401 (acpMCPAuthorizedQ), a call that was queued before is rejected, and housekeeping forgets the
   token. So does a command line that no longer runs OpenCode's own program, with Automatic. *)
VerificationTest[
    withMCPState @ Module[ { w1, w2, t1, t2, before, t0 = AbsoluteTime[ ] },
        $mcpRuns = { }; $mcpRejects = { };
        w1 = mcpWindow[ <| |>, "Connection" -> "off-1" ];
        w2 = mcpWindow[ <| |>, "Connection" -> "off-2", "Agent" -> "OpenCode" ];
        t1 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w1, "off-1" ];
        t2 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w2, "off-2" ];
        before = acpMCPAuthorizedQ /@ { t1, t2 };
        PreemptProtect[
            acpMCPEnqueue @ fakeInfo[ "Queued", t1 ];
            acpWindowUpdate[ w1, <| #, "Settings" -> <| "ACPMCPServer" -> False |> |> & ];
            acpWindowUpdate[ w2, <| #, "Settings" -> <| "ACPAgentCommandLine" -> { "/usr/bin/env", "opencode", "acp" } |> |> & ]
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        {
            before,
            acpMCPAuthorizedQ /@ { t1, t2 },
            $mcpRuns,
            $mcpRejects,
            mcpLogSince[ t0, "MCPToolRejected" ],
            Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens,
            acpWindowGet[ w1, "Connection" ]
        }
    ],
    {
        { True, True },
        { False, False },
        { },
        { { "Queued", "The ACP connection that made this call has ended." } },
        { <| "Tool" -> "Queued" |> },
        <| |>,
        "off-1"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Token-SettingOffRevokes"
]

(* The token is a secret: it is in no window record (nor the parameter's result anywhere but the request) *)
VerificationTest[
    withMCPState @ Module[ { w, token },
        w     = mcpWindow[ <| |>, "Connection" -> "conn-s", "Capabilities" -> $mcpHTTPCapabilities ];
        token = acpMCPConnectionStarted[ w, "conn-s" ];
        acpMCPServersParam @ w;
        {
            StringQ @ token,
            StringFreeQ[ ToString[ acpWindowGet @ w, InputForm ], token ],
            StringFreeQ[ ToString[ mcpDebugLog[ ], InputForm ], token ]
        }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Token-NotInRecord"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Queue*)

(* The handler only queues the call; the pump drains the queue (no notebook front end): it evaluates the call and gives
   the value to the call's response function. The responders are forgotten once the call has left the queue. *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ] },
        $mcpRuns = { }; $mcpResults = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q1" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q1" ];
        {
            acpMCPEnqueue @ fakeInfo[ "list_notebooks", token ],
            mcpWait[ $mcpRuns =!= { } && Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ],
            $mcpRuns,
            $mcpResults,
            $mcpRejects,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpResponders,
            mcpLogSince[ t0, "MCPToolCall" ]
        }
    ],
    {
        Null,
        True,
        { "list_notebooks" },
        { { "list_notebooks", "list_notebooks" } },
        { },
        <| |>,
        { <| "Tool" -> "list_notebooks", "Mode" -> "Pump", "Status" -> "OK", "Waited" -> _? NumberQ, "Seconds" -> _? NumberQ |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-Drain"
]

(* Calls run in the order they were queued, one after the other, and the status says what the response function gave
   (Null: the call was answered or cancelled while the tool ran) *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ] },
        $mcpRuns = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q2" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q2" ];
        PreemptProtect[
            acpMCPEnqueue @ fakeInfo[ "A", token ];
            acpMCPEnqueue @ fakeInfo[ "B", token, <| "id" -> 2, "result" -> <| "isError" -> True |> |> ];
            acpMCPEnqueue @ fakeInfo[ "C", token, <| "id" -> 3, "error" -> <| "code" -> -32603 |> |> ];
            acpMCPEnqueue @ fakeInfo[ "D", token, Null ]
        ];
        mcpWait[ Length @ $mcpRuns === 4 && Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } ];
        { $mcpRuns, Lookup[ mcpLogSince[ t0, "MCPToolCall" ], { "Tool", "Status" } ] }
    ],
    { { "A", "B", "C", "D" }, { { "A", "OK" }, { "B", "Error" }, { "C", "Error" }, { "D", "NotSent" } } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-Order"
]

(* Other main link jobs (acpMainLinkRun: the preparation of a message's attachments, showing the edits of a turn) are run
   by the same drain, in turn with the tool calls, in the order they were queued; a job leaves the queue before it
   runs, and the pump keeps running while one waits *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ], jobs = { }, waiting },
        $mcpRuns = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q9" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q9" ];
        PreemptProtect[
            acpMainLinkRun[ w, AppendTo[ jobs, { "J1", $mcpRuns, Length @ Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs } ], "TestJob" ];
            acpMCPEnqueue @ fakeInfo[ "A", token ];
            acpMainLinkRun[ w, AppendTo[ jobs, { "J2", $mcpRuns, Length @ Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs } ] ];
            waiting = Wolfram`Chatbook`ACP`MCP`Private`waitingQ[ ]
        ];
        {
            waiting,
            mcpWait[ Length @ jobs === 2 && Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ],
            jobs,
            Lookup[ mcpLogSince[ t0, "MainLinkJob" ], { "Label", "Mode" } ],
            Wolfram`Chatbook`ACP`MCP`Private`waitingQ[ ]
        }
    ],
    { True, True, { { "J1", { }, 1 }, { "J2", { "A" }, 0 } }, { { "TestJob", "Pump" }, { "Job", "Pump" } }, False },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-MainLinkJobs"
]

(* A call whose connection has ended is rejected without running it; one that is no longer active (answered,
   cancelled, its client gone) is skipped *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ] },
        $mcpRuns = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q3" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q3" ];
        acpWindowSet[ w, "Connection", None ];
        PreemptProtect[
            acpMCPEnqueue @ fakeInfo[ "Ended", token ];
            acpMCPEnqueue @ fakeInfo[ "Unknown", "not-a-token" ];
            acpMCPEnqueue @ fakeInfo[ "Inactive", token, $mcpOKResponse, False ]
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        { $mcpRuns, $mcpRejects, mcpLogSince[ t0, "MCPToolRejected" ], mcpLogSince[ t0, "MCPToolSkipped" ] }
    ],
    {
        { },
        {
            { "Ended", "The ACP connection that made this call has ended." },
            { "Unknown", "The ACP connection that made this call has ended." }
        },
        { <| "Tool" -> "Ended" |>, <| "Tool" -> "Unknown" |> },
        { <| "Tool" -> "Inactive" |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-RejectAndSkip"
]

(* An internal error never leaves the agent waiting: the call is answered with an error, and the drain goes on *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ] },
        $mcpRuns = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q4" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q4" ];
        PreemptProtect[
            acpMCPEnqueue @ <| fakeInfo[ "Throws", token ], "EvaluationExpression" -> HoldCompleteForm[ Throw @ $mcpTestThrow ] |>;
            acpMCPEnqueue @ fakeInfo[ "After", token ]
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        {
            $mcpRuns,
            $mcpRejects,
            Count[ mcpLogSince[ t0, "Uncaught" ], KeyValuePattern[ "Value" -> $mcpTestThrow ] ]
        }
    ],
    { { "After" }, { { "Throws", "The tool call failed because of an internal error in Chatbook." } }, 1 },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-InternalError"
]

(* The response function gives a Failure for an internal error in AgentTools while it claimed or answered the call: a
   call that is still active afterwards is answered with an error, one that AgentTools answered is not *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ] },
        $mcpRuns = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q6" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q6" ];
        PreemptProtect[
            acpMCPEnqueue @ fakeInfo[ "Active", token, Failure[ "Internal", <| |> ] ];
            acpMCPEnqueue @ <|
                fakeInfo[ "Answered", token, Failure[ "Internal", <| |> ] ],
                "ActiveQ" -> Function[ ! MemberQ[ $mcpRuns, "Answered" ] ]
            |>
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        { $mcpRuns, $mcpRejects, Lookup[ mcpLogSince[ t0, "MCPToolCall" ], { "Tool", "Status" } ] }
    ],
    {
        { "Active", "Answered" },
        { { "Active", "The tool call failed because of an internal error in Chatbook." } },
        { { "Active", "Error" }, { "Answered", "Error" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-RunFailure"
]

(* An abort (Alt+.) of a running call gives $Aborted to its response function (AgentTools answers it "The tool call was
   aborted by the user."), and the drain goes on with the next call *)
VerificationTest[
    withMCPState @ Module[ { w, token },
        $mcpRuns = { }; $mcpResults = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q8" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q8" ];
        PreemptProtect[
            acpMCPEnqueue @ <| fakeInfo[ "Aborted", token ], "EvaluationExpression" -> HoldCompleteForm[ Abort[ ] ] |>;
            acpMCPEnqueue @ fakeInfo[ "After", token ]
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        { $mcpRuns, $mcpResults, $mcpRejects }
    ],
    { { "After" }, { { "Aborted", $Aborted }, { "After", "After" } }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-Abort"
]

(* An abort that comes after the tool ran but before the response function claimed the call (here: the response
   function aborts) ends the drain with the call still queued; the call is rejected, so the next drain skips it rather
   than running the tool again. The drains run here, in a main link evaluation without AbortProtect, like the pump
   button's (the pump's own drain runs in AbortProtect). *)
VerificationTest[
    withMCPState @ Module[ { w, token, first },
        $mcpRuns = { }; $mcpRejects = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q9" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q9" ];
        PreemptProtect[
            Wolfram`Chatbook`ACP`MCP`Private`queueCall @ <| fakeInfo[ "write_cells", token ], "ResponseFunction" -> Function[ Abort[ ] ] |>;
            first = CheckAbort[ Wolfram`Chatbook`ACP`MCP`Private`drainQueue[ "MainLinkTest" ], "Aborted" ];
            {
                first,
                Length @ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue,
                Wolfram`Chatbook`ACP`MCP`Private`drainQueue[ "MainLinkTest" ],
                $mcpRuns,
                $mcpRejects,
                Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue,
                Wolfram`Chatbook`ACP`MCP`Private`$mcpResponders
            }
        ]
    ],
    {
        "Aborted",
        1,
        Null,
        { "write_cells" },
        { { "write_cells", "The tool call failed because of an internal error in Chatbook." } },
        { },
        <| |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-AbortBeforeAnswer"
]

(* The queue never holds the bearer token, although the call's response and Reject functions do (as AgentTools' own): a
   tool's internal failure that it does not catch itself is logged (as "Uncaught", and its message as "Message") with
   the evaluation stack ("Stack" :> $stack, in the failure's data), which must not show it (the stack has the drain's
   frames, such as runJob), nor may anything else in the log, such as a message from inside the response function
   (the message of an internal error of AgentTools' while it answers keeps a stack that shows the function); the call
   is rejected *)
VerificationTest[
    withMCPState @ Module[ { w, token, t0 = AbsoluteTime[ ], queued, log, stacks },
        $mcpRejects = { };
        w      = mcpWindow[ <| |>, "Connection" -> "conn-q7" ];
        token  = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q7" ];
        queued = PreemptProtect[
            acpMCPEnqueue @ <|
                fakeInfo[ "read_cells", token ],
                "EvaluationExpression" -> HoldCompleteForm @ Wolfram`Chatbook`Common`throwInternalFailure @ mcpFailingCall[ 1 ]
            |>;
            acpMCPEnqueue @ <|
                fakeInfo[ "Responds", token ],
                "ResponseFunction" -> With[ { t = token }, Function[ Message[ General::mcpTestToken, t ]; Failure[ "Internal", <| |> ] ] ]
            |>;
            { FreeQ[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue, token ], ! FreeQ[ Wolfram`Chatbook`ACP`MCP`Private`$mcpResponders, token ] }
        ];
        mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        log    = Select[ mcpDebugLog[ ], #[ "Time" ] >= t0 & ];
        stacks = Cases[
            log /. failure_Failure :> With[ { data = Last @ failure }, data /; True ],
            data_Association /; KeyExistsQ[ data, "Stack" ] :> Lookup[ data, "Stack" ],
            Infinity
        ];
        {
            Cases[ $mcpRejects, { "read_cells", text_ } :> text ],
            Length @ mcpLogSince[ t0, "Uncaught" ] > 0,
            MatchQ[ stacks, { { __ }.. } ] && AnyTrue[ stacks, StringContainsQ[ ToString[ #, InputForm ], "runJob" ] & ],
            StringFreeQ[ ToString[ log, InputForm ], token ],
            StringFreeQ[ ToString[ stacks, InputForm ], token ],
            queued
        }
    ],
    { { "The tool call failed because of an internal error in Chatbook." }, True, True, True, True, { True, True } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-TokenNotInStack"
]

(* The pump keeps running while calls wait (only they decide it here: no dirty symbols, background runs, windows or
   server), and while the server runs; a running drain takes new calls itself (the kick does nothing) *)
VerificationTest[
    withMCPState @ Block[
        {
            Wolfram`Chatbook`ACP`State`Private`$dirty      = <| |>,
            Wolfram`Chatbook`ACP`Common`acpBackgroundRunsQ = False &,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpServer    = None
        },
        Wolfram`Chatbook`ACP`MCP`Private`queueCall @ fakeInfo[ "Waiting", "x" ];
        Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining = True;
        $mcpRuns = { };
        {
            acpMCPPendingQ[ ],
            Wolfram`Chatbook`ACP`State`Private`publisherNeededQ[ ],
            acpMCPKick[ ],
            Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ],
            Length @ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue,
            $mcpRuns,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue = { };
            Wolfram`Chatbook`ACP`State`Private`publisherNeededQ[ ],
            Wolfram`Chatbook`ACP`MCP`Private`$mcpServer = $mcpFakeServer;
            Wolfram`Chatbook`ACP`State`Private`publisherNeededQ[ ]
        }
    ],
    { True, True, Null, Null, 1, { }, False, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-PumpAlive"
]

(* An abort (Alt+.) at any point of a drain never leaves it claimed, which would stop every later drain: the claim is
   made where an abort can't interrupt it, and only a claim that was made is released. The drains here are aborted
   at random points (an empty queue: each drain only claims, releases and cleans up). *)
VerificationTest[
    withMCPState @ Block[ { Wolfram`Chatbook`ACP`MCP`Private`$mcpPumpNotebook = None },
        Module[ { stuck },
            stuck = BlockRandom[
                Table[
                    Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining = False;
                    TimeConstrained[ While[ True, acpMCPDrain[ ] ], RandomReal[ { 0.002, 0.02 } ] ];
                    TrueQ @ Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining,
                    { 300 }
                ],
                RandomSeeding -> 2
            ];
            { Count[ stuck, True ], Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue }
        ]
    ],
    { 0, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-DrainAbortReleases"
]

(* The watchdog: calls that wait with no drain running are drained again once the last trigger is older than
   $mcpRetriggerDelay (the front end merges triggers and drops a pending run when the evaluation ahead of it is
   aborted) *)
VerificationTest[
    withMCPState @ Module[ { w, token },
        $mcpRuns = { };
        w     = mcpWindow[ <| |>, "Connection" -> "conn-q5" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-q5" ];
        Wolfram`Chatbook`ACP`MCP`Private`$mcpLastKick = AbsoluteTime[ ];
        Wolfram`Chatbook`ACP`MCP`Private`queueCall @ fakeInfo[ "Stranded", token ]; (* queued without a kick *)
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        {
            $mcpRuns,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpLastKick = AbsoluteTime[ ] - 10;
            Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
            mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } ];
            $mcpRuns
        }
    ],
    { { }, { "Stranded" } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Queue-Watchdog"
]

(* Only a notebook front end's kernel fires the pump button: a plain kernel has no front end, and UsingFrontEnd's
   main evaluation has $Notebooks and a FrontEndObject but no parent link (its pump tasks see no front end at all) *)
VerificationTest[
    Which[
        MatchQ[ $ParentLink, _LinkObject ], Missing[ "TestSkipped" ], (* the tests run in a notebook front end's kernel *)
        ! TrueQ @ $mcpFrontEndQ, { Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ[ ], Missing[ "NoFrontEnd" ] },
        True, {
            Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ[ ],
            UsingFrontEnd @ { TrueQ @ $Notebooks, MatchQ[ $FrontEnd, _FrontEndObject ], Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ[ ] }
        }
    ],
    Missing[ "TestSkipped" ] | { False, Missing[ "NoFrontEnd" ] } | { False, { True, True, False } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-NotebookFrontEndQ"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tools*)

(* The Notebook Assistant's tools, resolved as its chats resolve them: the notebook tools where they are supported (else
   notebook_reader), the user's tool selections for the Notebook Assistant's persona, the evaluator in session mode
   with the expression URI prompt, as in the Notebook Assistant; the settings are a chat's (the model is not resolved).
   Of the tools that the Notebook Assistant selects by default, only web_fetcher is left out (OpenCode has its own), so
   web_searcher's results don't ask for it, and activate_skill (the agent doesn't get the list of skills); file_reader
   is kept (it needs 15.1, so it is enabled here). *)
VerificationTest[
    Module[ { resolve, names, fetchHintQ, full, unfiltered, selected, plain },
        resolve    = Wolfram`Chatbook`ACP`MCP`Private`resolveToolState;
        names      = Function[ state, #[ "Name" ] & /@ Values @ state[ "Tools" ] ];
        fetchHintQ = Function[ state,
            Block[ { Wolfram`Chatbook`Common`$selectedTools = state[ "Tools" ] },
                StringContainsQ[ Wolfram`Chatbook`Tools`Private`$webSearchResultTemplate[ "results" ], "web_fetcher" ]
            ]
        ];
        { full, unfiltered, selected } = Block[
            {
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
                Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = False &,
                Wolfram`Chatbook`Tools`Private`$readFileEnabled              = True
            },
            {
                resolve[ ],
                Block[ { Wolfram`Chatbook`ACP`MCP`Private`$mcpLeftOutTools = { } }, resolve[ ] ],
                Block[
                    {
                        Wolfram`Chatbook`ACP`MCP`Private`frontEndToolSettings = <|
                            "ToolSelections"    -> <| "WolframAlpha" -> <| "WolframAIAssistant" -> False |> |>,
                            "ToolSelectionType" -> <| "WebSearcher" -> All |>
                        |> &
                    },
                    resolve[ ]
                ]
            }
        ];
        plain = Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = False & }, resolve[ ] ];
        {
            mcpToolNames @ names @ full,
            MemberQ[ names @ full, "file_reader" ],
            Complement[ names @ unfiltered, names @ full ],
            { fetchHintQ @ unfiltered, fetchHintQ @ selected },
            KeyTake[ full[ "ToolOptions", "WolframLanguageEvaluator" ], { "Method", "AppendURIPrompt" } ],
            full[ "Settings", "WorkspaceChat" ],
            Replace[ full[ "Settings", "LLMEvaluator" ], KeyValuePattern[ "Name" -> name_ ] :> name ],
            full[ "Settings", "Model", "ResolvedModel" ],
            Complement[ names @ selected, names @ full ],
            Complement[ names @ full, names @ selected ],
            Intersection[ names @ plain, { "list_notebooks", "notebook_reader", "read_cells", "write_cells" } ]
        }
    ],
    {
        $mcpToolNames,
        True,
        { "activate_skill", "web_fetcher" },
        { True, False },
        <| "Method" -> "Session", "AppendURIPrompt" -> True |>,
        True,
        "WolframAIAssistant",
        True,
        { "web_searcher" },
        { "wolfram_alpha" },
        { "notebook_reader" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolState-Resolve"
]

(* The user's "NotebookEditing" setting for the front end, by its value (Automatic, True, False), decides about the
   notebook tools as in a Notebook Assistant chat: they are on by default, except where notebook editing is a preview
   (without snapshots) *)
VerificationTest[
    If[ ! TrueQ @ $mcpFrontEndQ, Missing[ "TestSkipped" ], Function[ preview,
        Function[ setting,
            With[
                {
                    settings = Block[
                        { CurrentChatSettings = If[ #2 === "NotebookEditing", setting, Automatic ] & },
                        UsingFrontEnd @ Wolfram`Chatbook`ACP`MCP`Private`frontEndToolSettings[ ]
                    ]
                },
                Block[
                    {
                        Wolfram`Chatbook`ACP`MCP`Private`frontEndToolSettings        = settings &,
                        Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True &,
                        Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = preview &
                    },
                    KeyExistsQ[ Wolfram`Chatbook`ACP`MCP`Private`resolveToolState[ ][ "Tools" ], # ] & /@ { "WriteCells", "NotebookReader" }
                ]
            ]
        ] /@ { Automatic, True, False }
    ] /@ { False, True } ],
    Missing[ "TestSkipped" ] | {
        { { True, False }, { True, False }, { False, True } },
        { { False, True }, { True, False }, { False, True } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolState-NotebookEditing"
]

(* While the pump interrupts a Chatbook evaluation on the main link (a chat that waits for its answer: its catchTop and
   withChatState are Blocked to # &), no server is started and nothing is loaded or resolved (acpConnect tries again
   later). Resolving keeps the chat globals that withChatState sets without a Block (the user's last chat's). *)
VerificationTest[
    withMCPState @ Module[ { loads = 0, results },
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`$mcpUnavailableLogged = True,
                Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools = (loads++; Failure[ "AgentToolsMissing", <| |> ]) &
            },
            results = {
                Block[ { Wolfram`Chatbook`Common`withChatState = # & }, acpMCPEnsureServer[ ] ],
                Block[ { Wolfram`Chatbook`Common`catchTop = # & }, acpMCPEnsureServer[ ] ],
                loads,
                acpMCPEnsureServer[ ],
                loads
            }
        ];
        Append[
            results,
            Block[ { Wolfram`Chatbook`Common`$lastTask = "chat-task", Wolfram`Chatbook`Common`$lastCellObject = "chat-cell" },
                Wolfram`Chatbook`ACP`MCP`Private`resolveToolState[ ];
                { Wolfram`Chatbook`Common`$lastTask, Wolfram`Chatbook`Common`$lastCellObject }
            ]
        ]
    ],
    {
        Missing[ "ChatbookEvaluation" ],
        Missing[ "ChatbookEvaluation" ],
        0,
        Failure[ "AgentToolsMissing", _ ],
        1,
        { "chat-task", "chat-cell" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolState-ChatbookEvaluation"
]

(* A connect that has to start the server while the pump interrupts a Chatbook evaluation (acpMCPEnsureServer gives
   Missing) opens no connection yet: it runs again shortly, and the attempt counts as scheduled then, so that
   checkStuckConnect does not take the wait for a stuck attempt *)
VerificationTest[
    withMCPState @ Module[ { w, opened = 0, scheduled = { }, t0 = AbsoluteTime[ ] },
        w = mcpWindow[
            <| "ACPMCPServer" -> True |>,
            "Status" -> "Connecting", "ConnectToken" -> "token-d1", "ConnectScheduledAt" -> 0, "ConnectAttempts" -> 1
        ];
        Block[
            {
                acpLoadACPLink         = True &,
                acpAgentSpec           = <| "Name" -> "MockMCPAgent", "Command" -> { "mock" } |> &,
                acpSetPersistedSetting = Null &,
                acpMCPEnsureServer     = Missing[ "ChatbookEvaluation" ] &,
                acpSchedule            = Function[ eval, AppendTo[ scheduled, HoldForm @ eval ]; Null, HoldFirst ],
                Wolfram`Chatbook`ACP`Connection`Private`openConnection = (opened++; $Failed) &
            },
            Wolfram`Chatbook`ACP`Connection`Private`acpConnect[ w, "token-d1" ]
        ];
        {
            opened,
            scheduled,
            acpWindowGet[ w, "Status" ],
            acpWindowGet[ w, "ConnectScheduledAt" ] >= t0,
            acpWindowGet[ w, "ConnectAttempts" ],
            mcpLogSince[ t0, "ConnectDeferred" ]
        }
    ],
    {
        0,
        { HoldForm[ Wolfram`Chatbook`ACP`Connection`Private`acpConnect[ _NotebookObject, "token-d1" ] ] },
        "Connecting",
        True,
        1,
        { <| "Reason" -> "ChatbookEvaluation" |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Connect-WaitsForChatbookEvaluation"
]

(* The instructions name the tools that the server offers: the notebook tools' part, the cell syntax and the links in
   cells only with them, the evaluator's part only with the evaluator. When the user sees an edit depends on whether
   notebook editing is a preview (without snapshots). *)
VerificationTest[
    Module[ { instructions, tools, full, staged, plain, none },
        instructions = Wolfram`Chatbook`ACP`MCP`Private`mcpInstructions;
        { full, staged } = Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = False & },
            tools = Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = True & },
                Wolfram`Chatbook`ACP`MCP`Private`resolveToolState[ ][ "Tools" ]
            ];
            {
                instructions @ tools,
                Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ = True & }, instructions @ tools ]
            }
        ];
        plain = instructions @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = False & },
            Wolfram`Chatbook`ACP`MCP`Private`resolveToolState[ ][ "Tools" ]
        ];
        none  = instructions @ <| |>;
        Function[ text,
            StringContainsQ[ text, # ] & /@ {
                "list_notebooks", "\"selection\"", "right after each call", "does not change during your turn", "<cell id=",
                "![label](attachment://", "wolfram_language_evaluator", "kernel session"
            }
        ] /@ { full, staged, plain, none }
    ],
    {
        { True, True, True, False, True, True, True, True },
        { True, True, False, True, True, True, True, True },
        { False, False, False, False, False, False, True, True },
        { False, False, False, False, False, False, False, False }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Instructions"
]

(* Each call runs with the state that the tools read: the resolved tools, options and settings of the server, and the
   chat of the calling window (its ConversationUUID, which main's notebook tools key their snapshots by); the call's
   edits of open notebooks are shown after it, in the same state, and the window's chat is noted for the edits that are
   shown at the end of the turn. Nothing is left in the global state (also not the sources of citations that a call
   adds, as Wolfram|Alpha does). *)
VerificationTest[
    withMCPState @ Module[
        { w1, w2, t1, t2, seen = { }, shown = { }, chats, before = $ChatHandlerData, sources = Wolfram`Chatbook`Common`$sources },
        w1 = mcpWindow[ <| |>, "Connection" -> "conn-s1" ];
        w2 = mcpWindow[ <| |>, "Connection" -> "conn-s2" ];
        t1 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w1, "conn-s1" ];
        t2 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w2, "conn-s2" ];
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`$mcpServer = <|
                    $mcpFakeServer,
                    "ToolState" -> <|
                        "Tools"       -> <| "ReadCells" -> "read" |>,
                        "ToolOptions" -> <| "WolframLanguageEvaluator" -> <| "Method" -> "Session" |> |>,
                        "Settings"    -> <| "MaxContextTokens" -> 1234 |>
                    |>
                |>,
                Wolfram`Chatbook`ACP`MCP`Private`windowChat = Replace[ #, { w1 -> "chat-1", w2 -> "chat-2", _ -> None } ] &,
                Wolfram`Chatbook`Common`showToolCallEdits = (AppendTo[ shown, Wolfram`Chatbook`Tools`NotebookTools`Private`currentChat[ ] ]) &
            },
            Scan[
                acpMCPEnqueue @ <|
                    fakeInfo[ "read_cells", # ],
                    "EvaluationExpression" -> HoldCompleteForm[
                        AppendTo[ seen, {
                            Wolfram`Chatbook`Tools`NotebookTools`Private`currentChat[ ],
                            Keys @ Wolfram`Chatbook`Common`$selectedTools,
                            Wolfram`Chatbook`Common`$toolOptions[ "WolframLanguageEvaluator", "Method" ],
                            Wolfram`Chatbook`$ChatHandlerData[ "ChatNotebookSettings", "MaxContextTokens" ],
                            Wolfram`Chatbook`$WorkspaceChat,
                            Wolfram`Chatbook`Common`$chatStopRequested,
                            Wolfram`Chatbook`Common`$sources
                        } ];
                        Wolfram`Chatbook`AddToSources[ "https://example.com/result", "a result" ];
                        "ok"
                    ]
                |> &,
                { t1, t2, t1 }
            ];
            mcpWait[ Length @ seen === 3 && Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ]
        ];
        chats = Wolfram`Chatbook`ACP`MCP`Private`$mcpWindowChats;
        {
            seen,
            shown,
            chats === <| w1 -> { "chat-1" }, w2 -> { "chat-2" } |>,
            $ChatHandlerData === before,
            Wolfram`Chatbook`Common`$sources === sources
        }
    ],
    {
        {
            { "chat-1", { "ReadCells" }, "Session", 1234, True, False, <| |> },
            { "chat-2", { "ReadCells" }, "Session", 1234, True, False, <| |> },
            { "chat-1", { "ReadCells" }, "Session", 1234, True, False, <| |> }
        },
        { "chat-1", "chat-2", "chat-1" },
        True,
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ToolState-PerCall"
]

(* The tools give an error as <| "Result" -> Failure[ ... ], "String" -> text |>: the response function gets a Failure
   with the text as its "String", which AgentTools sends as the text with isError; other results are passed on as they
   are *)
VerificationTest[
    withMCPState @ Module[ { w, token, error, results },
        $mcpResults = { };
        error = <|
            "Result" -> Failure[ "NotebookToolError", <| "MessageTemplate" -> "`1`", "MessageParameters" -> { "No snapshot is open." } |> ],
            "String" -> "No snapshot is open."
        |>;
        w     = mcpWindow[ <| |>, "Connection" -> "conn-e1" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-e1" ];
        With[ { e = error }, acpMCPEnqueue @ <| fakeInfo[ "edit_in_cell", token ], "EvaluationExpression" -> HoldCompleteForm @ e |> ];
        mcpWait[ $mcpResults =!= { } && Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        results = Wolfram`Chatbook`ACP`MCP`Private`mcpResult /@ { "text", <| "Result" -> HoldComplete[ 2 ], "String" -> "2" |> };
        {
            $mcpResults,
            results,
            If[ TrueQ @ $mcpTestsQ,
                Wolfram`AgentTools`Server`toolCallResult[ $mcpResults[[ 1, 2 ]], None ],
                Missing[ "TestSkipped" ]
            ]
        }
    ],
    {
        { { "edit_in_cell", Failure[ "NotebookToolError", KeyValuePattern[ "String" -> "No snapshot is open." ] ] } },
        { "text", <| "Result" -> HoldComplete[ 2 ], "String" -> "2" |> },
        Missing[ "TestSkipped" ] | <| "content" -> { <| "type" -> "text", "text" -> "No snapshot is open." |> }, "isError" -> True |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ErrorResult"
]

(* create_notebook makes a notebook of the agent's markdown with the chat formatter, as untrusted content (e.g. its HTML
   entities are kept as they are); the other tools run as they are (the cell syntax reads entities) *)
VerificationTest[
    withMCPState @ Module[ { w, token, seen = <| |> },
        w     = mcpWindow[ <| |>, "Connection" -> "conn-u1" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-u1" ];
        Scan[
            Function[ name,
                acpMCPEnqueue @ <|
                    fakeInfo[ name, token ],
                    "EvaluationExpression" -> HoldCompleteForm[
                        seen[ name ] = Wolfram`Chatbook`Common`importHTMLEntities[ "&lt;b&gt;" ];
                        "ok"
                    ]
                |>
            ],
            { "create_notebook", "write_cells" }
        ];
        mcpWait[ Length @ seen === 2 && Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
        seen
    ],
    <| "create_notebook" -> "&lt;b&gt;", "write_cells" -> "<b>" |>,
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-UntrustedText"
]

(* The edits that the calls of a window made and that were not shown after their call are shown for each of its chats,
   as main link jobs (here the pump drains them): when its chat is cleared (acpMCPShowEdits), and when its connection
   ended (housekeeping's pruneTokens); only once, and nothing for a window without calls. They wait for the user, as
   after Stop ($chatStopRequested), also if edits are applied without asking. *)
VerificationTest[
    withMCPState @ Module[ { w1, w2, w3, shown = { }, jobs },
        w1 = mcpWindow[ <| |>, "Connection" -> "conn-v1" ];
        w2 = mcpWindow[ <| |>, "Connection" -> "conn-v2" ];
        w3 = mcpWindow[ <| |>, "Connection" -> "conn-v3" ];
        Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w2, "conn-v2" ];
        Block[
            {
                Wolfram`Chatbook`Common`showChatEdits = (
                    AppendTo[
                        shown,
                        { Wolfram`Chatbook`Tools`NotebookTools`Private`currentChat[ ], Wolfram`Chatbook`Common`$chatStopRequested }
                    ]
                ) &
            },
            Wolfram`Chatbook`ACP`MCP`Private`noteWindowChat @@@ { { w1, "chat-a" }, { w1, "chat-b" }, { w1, "chat-a" }, { w2, "chat-c" } };
            acpMCPShowEdits /@ { w1, w1, w3 };
            jobs = Lookup[ Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs, "Label" ];
            mcpWait[ Length @ shown === 2 && Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
            (* w2's connection ends *)
            acpWindowSet[ w2, "Connection", None ];
            Wolfram`Chatbook`ACP`MCP`Private`pruneTokens[ ];
            mcpWait[ Length @ shown === 3 && Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ]
        ];
        { jobs, shown, Wolfram`Chatbook`ACP`MCP`Private`$mcpWindowChats, Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens }
    ],
    { { "ShowEdits", "ShowEdits" }, { { "chat-a", True }, { "chat-b", True }, { "chat-c", True } }, <| |>, <| |> },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ShowEdits"
]

(* An abort (Alt+.) while the edits are shown waits until all are: the job is not run again, and a hidden copy that it
   left out would keep other chats from editing the notebook. The drain runs here, without AbortProtect, like the pump
   button's. *)
VerificationTest[
    withMCPState @ Module[ { w, shown = { }, result },
        w = mcpWindow[ <| |>, "Connection" -> "conn-abort" ];
        PreemptProtect @ Block[
            {
                acpSchedule = Function[ eval, Null, HoldFirst ],
                Wolfram`Chatbook`Common`showChatEdits = (AppendTo[ shown, "first" ]; Abort[ ]; AppendTo[ shown, "second" ]) &
            },
            Wolfram`Chatbook`ACP`MCP`Private`noteWindowChat[ w, "chat-abort" ];
            acpMCPShowEdits[ w, False ];
            result = CheckAbort[ Wolfram`Chatbook`ACP`MCP`Private`drainQueue[ "MainLinkTest" ], "Aborted" ]
        ];
        { result, shown, Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs }
    ],
    { "Aborted", { "first", "second" }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ShowEdits-Abort"
]

(* However a turn ends (here by itself, with an error, or stopped by the user), finalizing it (UI.wl's acpFinalizeTurn)
   shows the edits that the calls of its window left, as a main link job for the chat that they ran for. Edits that the
   user lets be applied without asking ("AutoApplyNotebookEdits") are applied then (autoApplyEditsQ), but they wait
   after Stop, as in a Notebook Assistant chat. The Stop of such a chat ($chatStopRequested) doesn't count here. *)
VerificationTest[
    Function[ end,
        withMCPState @ Module[ { w, shown = { }, id = "acp-mcp-turn-end-" <> CreateUUID[ ] },
            w = mcpWindow[ <| |>, "Status" -> "Running", "CurrentTurn" -> id ];
            acpTurnCreate @ acpNewTurn @ <|
                "ID"        -> id,
                "Notebook"  -> w,
                "Prompt"    -> "prompt",
                "StartTime" -> AbsoluteTime[ ] - 10,
                "EndTime"   -> AbsoluteTime[ ] - 5,
                end
            |>;
            Block[
                {
                    CurrentChatSettings = #2 === "AutoApplyNotebookEdits" &,
                    Wolfram`Chatbook`Common`$chatStopRequested = True,
                    Wolfram`Chatbook`Common`showChatEdits = (
                        AppendTo[
                            shown,
                            {
                                Wolfram`Chatbook`Tools`NotebookTools`Private`currentChat[ ],
                                Wolfram`Chatbook`Tools`NotebookTools`Private`autoApplyEditsQ @ w
                            }
                        ]
                    ) &
                },
                Wolfram`Chatbook`ACP`MCP`Private`noteWindowChat[ w, "chat-turn" ];
                acpFinalizeTurn @ id;
                mcpWait[ shown =!= { } && Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ]
            ];
            { shown, Wolfram`Chatbook`ACP`MCP`Private`$mcpWindowChats, acpTurnGet @ id }
        ]
    ] /@ {
        <| "StopReason" -> "end_turn" |>,
        <| "Error" -> <| "Code" -> "TestError", "Message" -> "failed" |> |>,
        <| "StopReason" -> "cancelled", "ClientCancel" -> "Stop" |>
    },
    {
        { { { "chat-turn", True } }, <| |>, _Missing },
        { { { "chat-turn", True } }, <| |>, _Missing },
        { { { "chat-turn", False } }, <| |>, _Missing }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ShowEdits-TurnEnd"
]

(* New (UI.wl's acpNewChat), a restored session (Sessions.wl's restoreClearCells) and clearing the window's cells
   (Connection.wl's clearWindowCells) give the window a new chat (ConversationUUID): the edits that the calls left in
   the old chat are shown, as main link jobs for that chat. A front end is needed for the window's ConversationUUID (the
   window is a hidden notebook here, and the agent's session is not started again). *)
VerificationTest[
    If[ TrueQ @ $mcpFrontEndQ,
        UsingFrontEnd @ withMCPState @ Module[ { nbo, shown = { }, uuid, reset },
            nbo = NotebookPut @ Notebook[
                { Cell[ "transcript", "Text" ] },
                Visible      -> False,
                TaggingRules -> <| "ChatNotebookSettings" -> <| "ConversationUUID" -> "chat-old" |> |>
            ];
            acpWindowUpdate[ nbo, <| #, Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ nbo, $mcpProject, "MockMCPAgent", <| |> ] |> & ];
            uuid[ ] := CurrentValue[ nbo, { TaggingRules, "ChatNotebookSettings", "ConversationUUID" } ];
            (* a call ran for the window's chat, then the chat is replaced: { the chat whose edits were shown is the old
               one, the window has a new chat } *)
            reset[ f_ ] := Module[ { old = uuid[ ], count = Length @ shown },
                Wolfram`Chatbook`ACP`MCP`Private`noteWindowChat[ nbo, old ];
                f @ nbo;
                mcpWait[ Length @ shown > count && Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs === { } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
                { Drop[ shown, count ] === { old }, StringQ @ uuid[ ] && uuid[ ] =!= old }
            ];
            WithCleanup[
                Block[
                    {
                        acpCheckSession = Null &,
                        acpNewSession   = Null &,
                        Wolfram`Chatbook`ChatModes`Common`moveChatInputToTop = Null &,
                        Wolfram`Chatbook`Common`showChatEdits = (AppendTo[ shown, Wolfram`Chatbook`Tools`NotebookTools`Private`currentChat[ ] ]) &
                    },
                    reset /@ {
                        acpNewChat,
                        Wolfram`Chatbook`ACP`Sessions`Private`restoreClearCells[ #, False ] &,
                        Wolfram`Chatbook`ACP`Connection`Private`clearWindowCells
                    }
                ],
                NotebookClose @ nbo
            ]
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | { { True, True }, { True, True }, { True, True } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-ShowEdits-NewChat"
]

(* The notebooks that a permission request names, as main's notebook tools resolve them for the window's chat: a
   snapshot handle of the chat (with its title), an open notebook by its id (the start of its window's UUID), the start
   of the id or its title; others are left out. A front end is needed for the resolution (its notebooks are made up
   here). *)
VerificationTest[
    If[ TrueQ @ $mcpFrontEndQ,
        UsingFrontEnd @ Module[ { nbo, window = NotebookObject[ "acp-mcp-titles" ] },
            nbo = NotebookObject[ "fe-0000", "5de1d007-0000-4000-8000-000000000000" ];
            Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks = {
                        <| "NotebookObject" -> nbo, "ID" -> "5de1d007", "Title" -> "Orbits.nb", "File" -> None, "Modified" -> False |>
                    } &,
                    Wolfram`Chatbook`Tools`NotebookTools`Private`userNotebook = nbo &,
                    Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots = <|
                        "s1" -> <| "Chat" -> "chat-t1", "Title" -> "Data.nb", "Source" -> "/tmp/Data.nb", "SourceID" -> None, "Edits" -> None |>
                    |>,
                    Wolfram`Chatbook`ACP`MCP`Private`windowChat = Replace[ #, { window -> "chat-t1", _ -> None } ] &
                },
                {
                    acpNotebookTitles[ { "s1", "5de1d007", "5de1d0", "Orbits.nb", "no-such-notebook" }, window ],
                    acpNotebookTitles[ { "s1" }, NotebookObject[ "acp-mcp-other" ] ]
                }
            ]
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | {
        <|
            "s1"         -> <| "ID" -> "s1", "Title" -> "Data.nb" |>,
            "5de1d007"   -> <| "ID" -> "5de1d007", "Title" -> "Orbits.nb" |>,
            "5de1d0"     -> <| "ID" -> "5de1d007", "Title" -> "Orbits.nb" |>,
            "Orbits.nb"  -> <| "ID" -> "5de1d007", "Title" -> "Orbits.nb" |>
        |>,
        (* another chat has no snapshots: s1 is taken for the notebook the user is working in, as the tools take it *)
        <| "s1" -> <| "ID" -> "5de1d007", "Title" -> "Orbits.nb" |> |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-NotebookTitles"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Documentation Context*)

(* The warm-up of the documentation catalogs is one main link job per kernel session: a second connect queues nothing;
   installed databases and snippet descriptions make the catalogs ready *)
VerificationTest[
    withMCPState @ Block[
        {
            Wolfram`Chatbook`ACP`MCP`Private`$documentationState = None,
            Wolfram`Chatbook`Common`initializeRelatedDocumentation = Function[
                AppendTo[ $mcpRuns, "init" ];
                <| "VectorDatabases" -> { "SourceSelector", "Documentation" }, "SnippetIndexes" -> <| "Descriptions" -> 3 |> |>
            ]
        },
        Module[ { w = mcpWindow[ <| |> ], t0 = AbsoluteTime[ ], queued },
            $mcpRuns = { };
            queued = PreemptProtect[
                acpDocumentationWarmUp @ w;
                acpDocumentationWarmUp @ w;
                { Wolfram`Chatbook`ACP`MCP`Private`$documentationState, Lookup[ Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs, "Label" ] }
            ];
            {
                queued,
                mcpWait[ Wolfram`Chatbook`ACP`MCP`Private`$documentationState =!= "WarmingUp" ],
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState,
                $mcpRuns,
                mcpLogSince[ t0, "DocumentationWarmUp" ],
                acpDocumentationWarmUp @ w;
                Wolfram`Chatbook`ACP`MCP`Private`$mcpJobs
            }
        ]
    ],
    { { "WarmingUp", { "DocumentationWarmUp" } }, True, True, { "init" }, { <| "Ready" -> True |> }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Documentation-WarmUp"
]

(* Databases or descriptions that are not installed make no catalogs in this kernel session (a search would download
   them); an aborted warm-up is tried again at the next connect *)
VerificationTest[
    Block[ { Wolfram`Chatbook`ACP`MCP`Private`$documentationState = "WarmingUp" },
        {
            Block[
                {
                    Wolfram`Chatbook`Common`initializeRelatedDocumentation = Function[
                        <| "VectorDatabases" -> { "SourceSelector", Missing[ "NotInstalled" ] }, "SnippetIndexes" -> <| "Descriptions" -> 3 |> |>
                    ]
                },
                Wolfram`Chatbook`ACP`MCP`Private`documentationWarmUp[ ];
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState
            ],
            Block[
                {
                    Wolfram`Chatbook`Common`initializeRelatedDocumentation = Function[
                        <| "VectorDatabases" -> { "SourceSelector" }, "SnippetIndexes" -> <| "Descriptions" -> Missing[ "NotInstalled" ] |> |>
                    ]
                },
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState = "WarmingUp";
                Wolfram`Chatbook`ACP`MCP`Private`documentationWarmUp[ ];
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState
            ],
            Block[ { Wolfram`Chatbook`Common`initializeRelatedDocumentation = Function[ Abort[ ] ] },
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState = "WarmingUp";
                CheckAbort[ Wolfram`Chatbook`ACP`MCP`Private`documentationWarmUp[ ], Null ];
                Wolfram`Chatbook`ACP`MCP`Private`$documentationState
            ]
        }
    ],
    { False, False, None },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Documentation-NotInstalled"
]

(* A message gets a catalog only once the warm-up has finished, with typed text that is not a slash command, from a
   window whose sessions get the server with the documentation_lookup tool *)
VerificationTest[
    withMCPState @ Block[
        {
            Wolfram`Chatbook`ACP`MCP`Private`$documentationState = True,
            Wolfram`Chatbook`ACP`MCP`Private`toolState = <| "Tools" -> <| "DocumentationLookup" -> 1 |> |> &
        },
        Module[ { local, remote, noHTTP, window },
            local  = mcpWindow[ <| |>, "Connection" -> "conn-d1", "Capabilities" -> $mcpHTTPCapabilities ];
            remote = mcpWindow[ $mcpRemoteSettings, "Connection" -> "conn-d2", "Capabilities" -> $mcpHTTPCapabilities ];
            noHTTP = mcpWindow[ <| |>, "Connection" -> "conn-d3", "Capabilities" -> <| |> ];
            acpMCPConnectionStarted[ #1, #2 ] & @@@ { { local, "conn-d1" }, { remote, "conn-d2" }, { noHTTP, "conn-d3" } };
            window = acpWindowGet @ local;
            {
                acpDocumentationContextQ[ window, "Plot a sine wave" ],
                acpDocumentationContextQ[ window, #1 ] & /@ { "", " \n ", "/compact", "  /review this" },
                acpDocumentationContextQ[ acpWindowGet @ #1, "Plot a sine wave" ] & /@ { remote, noHTTP },
                Block[ { Wolfram`Chatbook`ACP`MCP`Private`$documentationState = #1 }, acpDocumentationContextQ[ window, "Plot a sine wave" ] ] & /@
                    { None, "WarmingUp", False },
                Block[ { Wolfram`Chatbook`ACP`MCP`Private`toolState = <| "Tools" -> <| "DocumentationSearcher" -> 1 |> |> & },
                    acpDocumentationContextQ[ window, "Plot a sine wave" ]
                ],
                acpDocumentationContextQ[ None, "Plot a sine wave" ]
            }
        ]
    ],
    { True, { False, False, False, False }, { False, False }, { False, False, False }, False, False },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Documentation-ContextQ"
]

(* The catalog block: RelatedDocumentation's catalog of the typed text without its header, wrapped in <system-update>
   tags with a header that names the server's tools (documentation_searcher only if the server offers it); no catalog
   for no results or a Failure, and no search while the pump interrupted a Chatbook evaluation or the drain *)
VerificationTest[
    withMCPState @ Block[
        {
            Wolfram`Chatbook`ACP`MCP`Private`$documentationState = True,
            Wolfram`Chatbook`ACP`MCP`Private`toolState = <| "Tools" -> <| "DocumentationLookup" -> 1, "DocumentationSearcher" -> 1 |> |> &,
            Wolfram`Chatbook`RelatedDocumentation = Function[ AppendTo[ $mcpRuns, { ## } ]; $mcpCatalog ],
            $mcpCatalog = "paclet:ref/Sin#1 - Plot sine\npaclet:ref/Plot#2 - Plot a function\n"
        },
        Module[ { w, window, block, t0 = AbsoluteTime[ ] },
            $mcpRuns = { };
            w = mcpWindow[ <| |>, "Connection" -> "conn-d4", "Capabilities" -> $mcpHTTPCapabilities ];
            acpMCPConnectionStarted[ w, "conn-d4" ];
            window = acpWindowGet @ w;
            block  = acpDocumentationContext[ window, "Plot a sine wave" ];
            {
                StringStartsQ[ block, "<system-update>\nHere are Wolfram documentation snippets" ],
                StringEndsQ[ block, "\n\npaclet:ref/Sin#1 - Plot sine\npaclet:ref/Plot#2 - Plot a function\n</system-update>" ],
                StringContainsQ[ block, "the documentation_lookup tool of the WolframFrontend MCP server" ],
                StringContainsQ[ block, "documentation_searcher" ],
                $mcpRuns,
                mcpLogSince[ t0, "DocumentationContext" ],
                Block[ { Wolfram`Chatbook`ACP`MCP`Private`toolState = <| "Tools" -> <| "DocumentationLookup" -> 1 |> |> & },
                    StringContainsQ[ acpDocumentationContext[ window, "Plot a sine wave" ], "documentation_searcher" ]
                ],
                Block[ { $mcpCatalog = "" }, acpDocumentationContext[ window, "thanks" ] ],
                Block[ { $mcpCatalog = Failure[ "SemanticSearchUnavailable", <| |> ] }, acpDocumentationContext[ window, "thanks" ] ],
                $mcpRuns = { };
                {
                    Block[ { Wolfram`Chatbook`Common`catchTop = # & }, acpDocumentationContext[ window, "Plot a sine wave" ] ],
                    Block[ { Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining = True }, acpDocumentationContext[ window, "Plot a sine wave" ] ],
                    acpDocumentationContext[ window, "/compact" ],
                    $mcpRuns
                }
            }
        ]
    ],
    {
        True,
        True,
        True,
        True,
        { { "Plot a sine wave", "CatalogPrompt", 50, "PromptHeader" -> False } },
        { KeyValuePattern @ { "Seconds" -> _? NumberQ, "Lines" -> 2 } },
        False,
        None,
        None,
        { None, None, None, { } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Documentation-Context"
]

(* A catalog that lists a Function Repository function (its short URI) also gets the base prompt's Function Repository
   instructions, which a Notebook Assistant chat adds for such a catalog, between the header and the lines *)
VerificationTest[
    withMCPState @ Block[
        {
            Wolfram`Chatbook`ACP`MCP`Private`$documentationState = True,
            Wolfram`Chatbook`ACP`MCP`Private`toolState = <| "Tools" -> <| "DocumentationLookup" -> 1 |> |> &,
            Wolfram`Chatbook`RelatedDocumentation = $mcpCatalog &,
            $mcpCatalog = "paclet:ref/Plot#2 - Plot a function\nresource:function/PlotGrid#3 - Plot grids\n"
        },
        Module[ { w, window, block, plain },
            w = mcpWindow[ <| |>, "Connection" -> "conn-d5", "Capabilities" -> $mcpHTTPCapabilities ];
            acpMCPConnectionStarted[ w, "conn-d5" ];
            window = acpWindowGet @ w;
            block  = acpDocumentationContext[ window, "Plot a grid" ];
            plain  = Block[ { $mcpCatalog = "paclet:ref/Plot#2 - Plot a function\n" }, acpDocumentationContext[ window, "Plot a grid" ] ];
            {
                StringContainsQ[
                    block,
                    "use the ones listed here.\n\n* ResourceFunctions published in the Function Repository" ~~ __ ~~
                        "ResourceFunction[\"SomeFunctionName\"][args]" ~~ __ ~~ "\n\npaclet:ref/Plot#2 - Plot a function\n"
                ],
                StringContainsQ[ plain, "ResourceFunction" ],
                StringContainsQ[ plain, "use the ones listed here.\n\npaclet:ref/Plot#2" ]
            }
        ]
    ],
    { True, False, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Documentation-FunctionRepository"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Pump Notebook*)

(* Hidden, never saved, excluded from AI, evaluated by the ACP windows' kernel; the button is queued and calls the drain
   by its full name *)
VerificationTest[
    Wolfram`Chatbook`ACP`MCP`Private`pumpNotebook[ "Local 2" ],
    Notebook[
        {
            Cell[
                BoxData @ ButtonBox[
                    "\"ACP MCP\"",
                    ButtonFunction :> Wolfram`Chatbook`ACP`Common`acpMCPDrain[ ],
                    Evaluator      -> "Local 2",
                    Method         -> "Queued",
                    BoxID          -> "ACPMCPPump"
                ],
                "Text",
                CellTags -> "ACPMCPPump"
            ]
        },
        Visible      -> False,
        Saveable     -> False,
        Evaluator    -> "Local 2",
        WindowTitle  -> "ACP MCP Pump",
        TaggingRules -> <| "ACPMCPPump" -> <| "KernelSessionID" -> $SessionID |>, "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |> |>
    ],
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-PumpNotebook-Expression"
]

(* In a front end (the button is never fired here): the notebook is made with its button's BoxObject; it is invisible,
   and the notebook tools (Tools/NotebookTools.wl) don't list it; making it again closes the earlier one, but not the pump of another kernel;
   cleaning keeps only the button's cell *)
VerificationTest[
    If[ TrueQ @ $mcpFrontEndQ,
        UsingFrontEnd @ Module[ { box1, nb1, visible, box2, nb2, other, listed, cleaned, result },
            other = NotebookPut @ Wolfram`Chatbook`ACP`MCP`Private`pumpNotebook[ "ACPMCPOtherKernel" ];
            box1  = Wolfram`Chatbook`ACP`MCP`Private`createPump[ "ACPMCPTestKernel" ];
            nb1   = Wolfram`Chatbook`ACP`MCP`Private`$mcpPumpNotebook;
            visible = { CurrentValue[ nb1, Visible ], MemberQ[ Notebooks[ ], nb1 ] };
            listed = Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks[ ];
            box2  = Wolfram`Chatbook`ACP`MCP`Private`createPump[ "ACPMCPTestKernel" ];
            nb2   = Wolfram`Chatbook`ACP`MCP`Private`$mcpPumpNotebook;
            NotebookWrite[ NotebookLocationSpecifier[ First @ Cells @ nb2, "After" ], Cell[ "printed", "Print" ], None ];
            cleaned = { Length @ Cells @ nb2, Wolfram`Chatbook`ACP`MCP`Private`cleanPumpNotebook[ ]; NotebookRead @ Cells @ nb2 };
            result = {
                MatchQ[ box1, _BoxObject ],
                visible,
                ! MemberQ[ Lookup[ listed, "NotebookObject", { } ], nb1 ],
                MatchQ[ box2, _BoxObject ] && box2 =!= box1,
                MemberQ[ Notebooks[ ], nb1 ],
                MemberQ[ Notebooks[ ], nb2 ] && MemberQ[ Notebooks[ ], other ],
                Wolfram`Chatbook`ACP`MCP`Private`pumpNotebookQ[ nb2, "ACPMCPTestKernel" ],
                Wolfram`Chatbook`ACP`MCP`Private`pumpNotebookQ[ other, "ACPMCPTestKernel" ],
                cleaned
            };
            Wolfram`Chatbook`ACP`MCP`Private`closePumpNotebooks[ "ACPMCPTestKernel" ];
            NotebookClose @ other;
            Append[ result, MemberQ[ Notebooks[ ], nb2 ] || MemberQ[ Notebooks[ ], other ] ]
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | {
        True,
        { False, True },
        True,
        True,
        False,
        True,
        True,
        False,
        { 2, { Cell[ BoxData[ _ButtonBox ], "Text", ___, CellTags -> "ACPMCPPump", ___ ] } },
        False
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-PumpNotebook-FrontEnd"
]

(* The pump button's kernel is never guessed: in a notebook front end's kernel, the first window that gets a token
   names it (its Evaluator), and until one has, the pump drains the queue itself instead of making a pump notebook; a
   kernel without a notebook front end makes no front end call for it. Here the button can't be fired, so after the
   pump notebook was made (for the named kernel) the pump drains the queue too. *)
VerificationTest[
    withMCPState @ Module[ { evaluator = $Failed, pumps = { }, w1, w2, t1, t2, t0 = AbsoluteTime[ ], plain, first },
        $mcpRuns = { };
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`windowEvaluator = (evaluator &),
                Wolfram`Chatbook`ACP`MCP`Private`fireTrigger     = False &,
                Wolfram`Chatbook`ACP`MCP`Private`createPump      = (AppendTo[ pumps, # ]; None) &
            },
            w1 = mcpWindow[ <| |>, "Connection" -> "ev-1" ];
            w2 = mcpWindow[ <| |>, "Connection" -> "ev-2" ];
            (* no notebook front end: the window's kernel is not read *)
            evaluator = "Local 2";
            Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w1, "ev-0" ];
            plain = Wolfram`Chatbook`ACP`MCP`Private`$mcpEvaluator;
            Block[ { Wolfram`Chatbook`ACP`MCP`Private`notebookFrontEndQ = True & },
                (* the window's Evaluator could not be read: still unknown *)
                evaluator = $Failed;
                t1 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w1, "ev-1" ];
                acpMCPEnqueue @ fakeInfo[ "A", t1 ];
                mcpWait[ $mcpRuns === { "A" } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ];
                first = { Wolfram`Chatbook`ACP`MCP`Private`$mcpEvaluator, pumps };
                evaluator = "Local 2";
                t2 = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w2, "ev-2" ];
                acpMCPEnqueue @ fakeInfo[ "B", t2 ];
                mcpWait[ $mcpRuns === { "A", "B" } && ! Wolfram`Chatbook`ACP`MCP`Private`$mcpDraining ]
            ]
        ];
        {
            plain,
            first,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpEvaluator,
            pumps,
            $mcpRuns,
            mcpLogSince[ t0, "MCPPumpFailed" ],
            Lookup[ mcpLogSince[ t0, "MCPToolCall" ], "Mode" ]
        }
    ],
    {
        None,
        { None, { } },
        "Local 2",
        { "Local 2" },
        { "A", "B" },
        { <| "Code" -> "NoEvaluator" |>, <| "Code" -> "Trigger" |> },
        { "Pump", "Pump" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-PumpNotebook-Evaluator"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Server Lifecycle*)

(* Housekeeping stops the server once no connection has had a valid token for $mcpIdleStopDelay seconds (the next
   connect starts it again); the pump keeps running for that while the server runs. A connect that finds the server
   running (acpMCPEnsureServer, right before its connection gets a token) starts the count again. *)
VerificationTest[
    withMCPState @ Module[ { w, t0 = AbsoluteTime[ ], valid, idle, connect, stopped },
        w = mcpWindow[ <| |>, "Connection" -> "idle-1" ];
        Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "idle-1" ];
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        valid = { Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince, acpMCPPendingQ[ ] };
        acpDisconnect[ w, "Test" ];
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        idle = {
            NumberQ @ Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince,
            AssociationQ @ Wolfram`Chatbook`ACP`MCP`Private`$mcpServer,
            Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens
        };
        Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince = AbsoluteTime[ ] - Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleStopDelay - 1;
        connect = Block[ { Wolfram`Chatbook`ACP`MCP`Private`serverRunningQ = True & },
            { acpMCPEnsureServer[ ] === $mcpFakeServer, Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince }
        ];
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        AppendTo[ connect, AssociationQ @ Wolfram`Chatbook`ACP`MCP`Private`$mcpServer ];
        Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince = AbsoluteTime[ ] - Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleStopDelay - 1;
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        stopped = { Wolfram`Chatbook`ACP`MCP`Private`$mcpServer, Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince, acpMCPPendingQ[ ] };
        { valid, idle, connect, stopped, mcpLogSince[ t0, "MCPServerStopped" ] }
    ],
    {
        { None, True },
        { True, True, <| |> },
        { True, None, True },
        { None, None, False },
        { <| "Reason" -> "Idle" |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-IdleStop"
]

(* The file descriptor guard: the limit is the soft limit of open files, at most select()'s FD_SETSIZE (1024). Above 75%
   of it, housekeeping stops the server and logs it, and no server is started again in the kernel session (also when
   the count is too high at the start); the sessions then get no MCP servers. *)
VerificationTest[
    withMCPState @ Module[ { fds = 700, soft = 524288, w, t0 = AbsoluteTime[ ], limits, below, above, start },
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`kernelFileDescriptors = (fds &),
                Wolfram`Chatbook`ACP`MCP`Private`softFileLimit         = (soft &)
            },
            limits = Table[ soft = s; Wolfram`Chatbook`ACP`MCP`Private`fileDescriptorLimit[ ], { s, { 524288, 256, None, 0 } } ];
            soft = 524288;
            w = mcpWindow[ <| |>, "Connection" -> "fd-1", "Capabilities" -> $mcpHTTPCapabilities ];
            Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "fd-1" ];
            Wolfram`Chatbook`ACP`MCP`Private`$mcpLastFdCheck = 0;
            Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
            below = { AssociationQ @ Wolfram`Chatbook`ACP`MCP`Private`$mcpServer, Wolfram`Chatbook`ACP`MCP`Private`$mcpFdLimitReached };
            fds = 800;
            Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ]; (* not due yet *)
            Wolfram`Chatbook`ACP`MCP`Private`$mcpLastFdCheck = 0;
            Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
            above = {
                Wolfram`Chatbook`ACP`MCP`Private`$mcpServer,
                Wolfram`Chatbook`ACP`MCP`Private`$mcpFdLimitReached,
                acpMCPServersParam @ w,
                acpMCPEnsureServer[ ]
            };
            (* a kernel that already holds too many when the server would start *)
            start = Block[
                {
                    Wolfram`Chatbook`ACP`MCP`Private`$mcpFdLimitReached = False,
                    Wolfram`Chatbook`ACP`MCP`Private`$mcpServer         = None
                },
                { acpMCPEnsureServer[ ], Wolfram`Chatbook`ACP`MCP`Private`$mcpFdLimitReached }
            ]
        ];
        { limits, below, above, start, mcpLogSince[ t0, "MCPServerFdLimit" ] }
    ],
    {
        { 1024, 256, 1024, 1024 },
        { True, False },
        { None, True, { }, Failure[ "MCPServerFdLimit", _ ] },
        { Failure[ "MCPServerFdLimit", _ ], True },
        { <| "FileDescriptors" -> 800, "Limit" -> 1024 |>, <| "FileDescriptors" -> 800, "Limit" -> 1024 |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-FdGuard"
]

(* The kernel's file descriptors are counted where /proc/self/fd exists (Linux), and nowhere else *)
VerificationTest[
    {
        Wolfram`Chatbook`ACP`MCP`Private`kernelFileDescriptors[ ],
        Wolfram`Chatbook`ACP`MCP`Private`fileDescriptorLimit[ ]
    },
    If[ $OperatingSystem === "Unix" && DirectoryQ[ "/proc/self/fd" ],
        { _Integer? Positive, _Integer? (1 <= # <= 1024 &) },
        { None, 1024 }
    ],
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-FdCount"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Server*)

(* AgentTools is loaded without putting its context on $ContextPath (unless it was there before Chatbook loaded it) *)
VerificationTest[
    ifMCP @ {
        acpMCPAvailableQ[ ],
        MemberQ[ $Packages, "Wolfram`AgentTools`" ],
        Wolfram`Chatbook`ACP`MCP`Private`$agentToolsLoaded,
        $mcpAgentToolsOnPath0 || ! MemberQ[ $ContextPath, "Wolfram`AgentTools`" ]
    },
    Missing[ "TestSkipped" ] | { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-AgentTools"
]

(* A loaded AgentTools that is too old (e.g. the installed one, which a front end's kernel loads at startup) is replaced
   only by the one of AGENTTOOLS_DIRECTORY, if that declares StartMCPSocketServer; otherwise the result is kept until the
   variable changes. A missing AgentTools is looked for again. (Made-up state: nothing is loaded.) *)
VerificationTest[
    Module[ { newQ = False, dir = None, paclet = None, gets = 0, t0 = AbsoluteTime[ ], status, steps },
        Block[
            {
                Wolfram`Chatbook`ACP`MCP`Private`$agentToolsLoaded      = None,
                Wolfram`Chatbook`ACP`MCP`Private`agentToolsLoadedQ     = True &,
                Wolfram`Chatbook`ACP`MCP`Private`socketServerFunctionQ = (newQ &),
                Wolfram`Chatbook`ACP`MCP`Private`agentToolsDirectory   = (dir &),
                Wolfram`Chatbook`ACP`MCP`Private`findAgentTools        = (paclet &),
                Wolfram`Chatbook`ACP`MCP`Private`getAgentTools         = (gets++; newQ = True) &
            },
            status = { Replace[ #, Failure[ tag_, as_ ] :> { tag, Lookup[ as, "Directory" ] } ], gets } &;
            steps = {
                (* no AGENTTOOLS_DIRECTORY: too old, and kept *)
                status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ],
                (paclet = "a-paclet"; status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ]),
                (* a directory without such an AgentTools: tried once *)
                (dir = "/dev/at1"; paclet = None; status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ]),
                (paclet = "a-paclet"; status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ]),
                (* another directory, with one: it is loaded *)
                (dir = "/dev/at2"; status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ]),
                status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ]
            };
            (* not loaded and not found: looked for again at the next connect *)
            Block[
                {
                    Wolfram`Chatbook`ACP`MCP`Private`$agentToolsLoaded  = None,
                    Wolfram`Chatbook`ACP`MCP`Private`agentToolsLoadedQ = False &,
                    Wolfram`Chatbook`ACP`MCP`Private`findAgentTools    = None &
                },
                AppendTo[
                    steps,
                    { status @ Wolfram`Chatbook`ACP`MCP`Private`loadAgentTools[ ], Wolfram`Chatbook`ACP`MCP`Private`$agentToolsLoaded }
                ]
            ]
        ];
        { steps, mcpLogSince[ t0, "MCPAgentToolsReloaded" ] }
    ],
    {
        {
            { { "AgentToolsTooOld", None }, 0 },
            { { "AgentToolsTooOld", None }, 0 },
            { { "AgentToolsTooOld", "/dev/at1" }, 0 },
            { { "AgentToolsTooOld", "/dev/at1" }, 0 },
            { True, 1 },
            { True, 1 },
            { { { "AgentToolsMissing", Missing[ "KeyAbsent", "Directory" ] }, 1 }, None }
        },
        { <| "Version" -> None |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-AgentTools-Reload"
]

(* One server per kernel: started once, then reused, with the tools it resolved; its start logs the port, the number of
   tools and the seconds that resolving them took *)
VerificationTest[
    ifMCP @ Module[ { t0 = AbsoluteTime[ ], first, second },
        acpMCPStopServer[ ];
        first  = acpMCPEnsureServer[ ];
        second = acpMCPEnsureServer[ ];
        {
            KeyDrop[ first, { "Object", "ToolState" } ],
            mcpToolNames @ Keys @ Association[ #[ "Name" ] -> # & /@ Values @ first[ "ToolState", "Tools" ] ],
            first === second,
            acpMCPServer[ ][ { "Name", "Path", "Token", "Running" } ],
            acpMCPServer[ ][ "URL" ] === first[ "URL" ],
            mcpLogSince[ t0, "MCPServerStarted" ]
        }
    ],
    Missing[ "TestSkipped" ] | {
        <| "URL" -> _String? (StringMatchQ[ "http://127.0.0.1:" ~~ DigitCharacter.. ~~ "/mcp" ]), "Port" -> _Integer, "StartedAt" -> _Real |>,
        $mcpToolNames,
        True,
        <| "Name" -> "WolframFrontend", "Path" -> "/mcp", "Token" -> None, "Running" -> True |>,
        True,
        { <| "Port" -> _Integer, "Tools" -> _Integer, "ToolSeconds" -> _? NumberQ |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-Start"
]

(* A server that stopped running (e.g. deleted by hand) is replaced at the next connect *)
VerificationTest[
    ifMCP @ Module[ { old },
        old = acpMCPServer[ ];
        DeleteObject @ old;
        { old[ "Running" ], acpMCPEnsureServer[ ][ "Object" ] =!= old, acpMCPServer[ ][ "Running" ] }
    ],
    Missing[ "TestSkipped" ] | { False, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-Restart"
]

(* Over HTTP: initialize (instructions, Chatbook's version), the Notebook Assistant's tools, a tool call through the
   queue (headless: list_notebooks lists nothing), and 401s for a missing or an unknown token, the token of a window
   whose setting was turned off, and a revoked one *)
VerificationTest[
    ifMCP @ Module[ { w, token, init, list, call, noAuth, wrong, off, revoked, t0 = AbsoluteTime[ ] },
        w     = mcpWindow[ <| |>, "Status" -> "Ready", "Connection" -> "conn-http" ];
        token = Wolfram`Chatbook`ACP`MCP`Private`issueToken[ w, "conn-http" ];
        init  = mcpHTTP[
            <|
                "jsonrpc" -> "2.0",
                "id"      -> 1,
                "method"  -> "initialize",
                "params"  -> <| "protocolVersion" -> "2025-06-18", "capabilities" -> <| |>, "clientInfo" -> <| "name" -> "test", "version" -> "1" |> |>
            |>,
            token
        ];
        list   = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 2, "method" -> "tools/list" |>, token ];
        call   = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 3, "method" -> "tools/call", "params" -> <| "name" -> "list_notebooks", "arguments" -> <| |> |> |>, token ];
        noAuth = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 4, "method" -> "tools/list" |>, { } ];
        wrong  = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 5, "method" -> "tools/list" |>, StringReverse @ token ];
        acpWindowUpdate[ w, <| #, "Settings" -> <| "ACPMCPServer" -> False |> |> & ];
        off = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 6, "method" -> "tools/list" |>, token ];
        acpWindowSet[ w, "Connection", None ];
        revoked = mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 7, "method" -> "tools/list" |>, token ];
        acpWindowDrop @ w;
        {
            init[ "StatusCode" ],
            KeyTake[ Developer`ReadRawJSONString[ init[ "Body" ] ][ "result" ], { "serverInfo", "instructions" } ],
            list[ "StatusCode" ],
            mcpToolNames @ Lookup[ Developer`ReadRawJSONString[ list[ "Body" ] ][ "result", "tools" ], "name" ],
            call[ "StatusCode" ],
            MapAt[ Developer`ReadRawJSONString, mcpBodyResult @ call[ "Body" ], { "content", 1, "text" } ],
            Lookup[ mcpLogSince[ t0, "MCPToolCall" ], { "Tool", "Mode", "Status" } ],
            { noAuth[ "StatusCode" ], wrong[ "StatusCode" ], off[ "StatusCode" ], revoked[ "StatusCode" ] }
        }
    ],
    Missing[ "TestSkipped" ] | {
        200,
        <|
            "serverInfo"   -> <| "name" -> "WolframFrontend", "version" -> Wolfram`Chatbook`Common`$thisPaclet[ "Version" ] |>,
            "instructions" -> _String? (StringContainsQ[ #, "list_notebooks" ] && StringContainsQ[ #, "<cell id=" ] &)
        |>,
        200,
        $mcpToolNames,
        200,
        <| "content" -> { <| "type" -> "text", "text" -> <| "notebooks" -> { }, "snapshots" -> { } |> |> }, "isError" -> False |>,
        { { "list_notebooks", "Pump", "OK" } },
        { 401, 401, 401, 401 }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-HTTP"
]

(* An idle server is stopped (its listener closes) and the next connect starts a new one *)
VerificationTest[
    ifMCP @ Module[ { old },
        old = acpMCPServer[ ];
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ]; (* no window has a valid token *)
        Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleSince = AbsoluteTime[ ] - Wolfram`Chatbook`ACP`MCP`Private`$mcpIdleStopDelay - 1;
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        { old[ "Running" ], acpMCPServer[ ], acpMCPEnsureServer[ ][ "Object" ] =!= old, acpMCPServer[ ][ "Running" ] }
    ],
    Missing[ "TestSkipped" ] | { False, None, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Server-IdleStopRestart"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Agent*)

(* The session gets the server with the token of its connection; the token is in no window record, debug log entry,
   persisted setting or notebook flag, and not in the server's summary box. The connect starts the server, in the pump,
   as for a real window (the agent tests below use that server). *)
VerificationTest[
    ifMCPAgent @ Module[ { servers, token, feSets = { }, t0 = AbsoluteTime[ ] },
        acpMCPStopServer[ ];
        $mcpW1 = mcpWindow[ <| |> ];
        Block[ { acpFESet = (AppendTo[ feSets, { ## } ]; #3) & },
            mcpConnect @ $mcpW1
        ];
        servers = First[ mcpServersOf[ mcpLastLog[ ], "session/new" ], None ];
        token   = mcpTokenOf @ servers;
        $mcpToken1 = token;
        {
            acpWindowGet[ $mcpW1, "Status" ],
            Length @ mcpLogSince[ t0, "MCPServerStarted" ],
            servers,
            servers[[ 1, "url" ]] === acpMCPServer[ ][ "URL" ],
            acpMCPAuthorizedQ @ token,
            mcpTokensOf @ $mcpW1 === { token },
            StringFreeQ[
                ToString[
                    {
                        acpWindowGet @ $mcpW1,
                        mcpDebugLog[ ],
                        feSets,
                        Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings,
                        ToBoxes @ acpMCPServer[ ]
                    },
                    InputForm
                ],
                token
            ]
        }
    ],
    Missing[ "TestSkipped" ] | { "Ready", 1, { $mcpEntryPattern }, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-SessionNew"
]

(* The agent calls the server like OpenCode: initialize (then notifications/initialized), tools/list, a tool call
   (headless: list_notebooks lists nothing), and requests with a wrong or no bearer token get 401 *)
VerificationTest[
    ifMCPAgent @ Module[ { log = mcpLastLog[ ], t0 = AbsoluteTime[ ], responses, initialized },
        mcpWriteScenario[ "cb-mcp-tools", <|
            "description" -> "Calls the session's MCP server the way OpenCode does",
            "steps"       -> {
                <| "type" -> "mcp_request", "method" -> "initialize", "as" -> "init" |>,
                <| "type" -> "mcp_request", "method" -> "tools/list", "as" -> "list" |>,
                <| "type" -> "mcp_request", "method" -> "tools/call", "params" -> <| "name" -> "list_notebooks", "arguments" -> <| |> |>, "as" -> "nbs" |>,
                <| "type" -> "mcp_request", "method" -> "tools/list", "headers" -> <| "Authorization" -> "Bearer wrong" |>, "as" -> "wrong" |>,
                <| "type" -> "mcp_request", "method" -> "tools/list", "headers" -> <| "Authorization" -> Null |>, "as" -> "none" |>,
                <| "type" -> "notify", "update" -> <| "sessionUpdate" -> "agent_message_chunk", "content" -> <| "type" -> "text", "text" -> "${mcpText:nbs}" |> |> |>,
                <| "type" -> "respond" |>
            }
        |> ];
        mcpStartTurn[ $mcpW1, "scenario:cb-mcp-tools" ];
        mcpWait[ mcpEvents[ log, "scenario_end" ] =!= { } && acpWindowGet[ $mcpW1, "Status" ] === "Ready", 30 ];
        responses   = mcpResponses @ log;
        initialized = SelectFirst[ mcpEvents[ log, "mcp_response" ], #[ "method" ] === "notifications/initialized" &, <| |> ];
        {
            Lookup[ responses, { "init", "list", "nbs", "wrong", "none" } ][[ All, "status" ]],
            responses[ "init", "body", "result", "serverInfo", "name" ],
            initialized[ "status" ],
            mcpToolNames @ Lookup[ responses[ "list", "body", "result", "tools" ], "name" ],
            MapAt[ Developer`ReadRawJSONString, responses[ "nbs", "body", "result" ], { "content", 1, "text" } ],
            Lookup[ mcpLogSince[ t0, "MCPToolCall" ], { "Tool", "Status" } ],
            mcpEvents[ log, "mcp_error" ]
        }
    ],
    Missing[ "TestSkipped" ] | {
        { 200, 200, 200, 401, 401 },
        "WolframFrontend",
        202,
        $mcpToolNames,
        <| "content" -> { <| "type" -> "text", "text" -> <| "notebooks" -> { }, "snapshots" -> { } |> |> }, "isError" -> False |>,
        { { "list_notebooks", "OK" } },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-Tools"
]

(* A reconnect resumes the session with the new connection's token; the old one is revoked *)
VerificationTest[
    ifMCPAgent @ Module[ { servers, token },
        acpReconnect @ $mcpW1;
        mcpWait[ acpWindowGet[ $mcpW1, "Status" ] === "Ready" && mcpRequestsIn[ mcpLastLog[ ], "session/resume" ] =!= { } ];
        servers = First[ mcpServersOf[ mcpLastLog[ ], "session/resume" ], None ];
        token   = mcpTokenOf @ servers;
        $mcpToken2 = token;
        Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
        {
            servers,
            token =!= $mcpToken1,
            acpMCPAuthorizedQ /@ { $mcpToken1, token },
            mcpTokensOf @ $mcpW1 === { token },
            mcpHTTP[ <| "jsonrpc" -> "2.0", "id" -> 1, "method" -> "tools/list" |>, $mcpToken1 ][ "StatusCode" ]
        }
    ],
    Missing[ "TestSkipped" ] | { { $mcpEntryPattern }, True, { False, True }, True, 401 },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-Resume"
]

(* The agent exits: its connection's token is revoked *)
VerificationTest[
    ifMCPAgent @ (
        mcpWriteScenario[ "cb-mcp-exit", <| "steps" -> { <| "type" -> "exit", "code" -> 3 |> } |> ];
        mcpStartTurn[ $mcpW1, "scenario:cb-mcp-exit" ];
        {
            mcpWait[ acpWindowGet[ $mcpW1, "Connection" ] === None ],
            acpMCPAuthorizedQ @ $mcpToken2
        }
    ),
    Missing[ "TestSkipped" ] | { True, False },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-ExitRevokes"
]

(* No server: the setting is off (no token either), or the agent does not support HTTP MCP servers *)
VerificationTest[
    ifMCPAgent @ Module[ { off, offLog, noHTTP, noHTTPLog },
        off = mcpWindow[ <| "ACPMCPServer" -> False |> ];
        mcpConnect @ off;
        offLog = mcpLastLog[ ];
        mcpWriteScenario[ "cb-mcp-nohttp", <|
            "agent" -> <|
                "agentCapabilities" -> <|
                    "loadSession"         -> True,
                    "mcpCapabilities"     -> <| "http" -> False, "sse" -> False |>,
                    "sessionCapabilities" -> <| "close" -> <| |>, "list" -> <| |>, "resume" -> <| |> |>
                |>
            |>
        |> ];
        $mcpProcessScenario = "cb-mcp-nohttp";
        noHTTP = mcpWindow[ <| |> ];
        mcpConnect @ noHTTP;
        noHTTPLog = mcpLastLog[ ];
        $mcpProcessScenario = None;
        {
            acpWindowGet[ off, "Status" ],
            mcpServersOf[ offLog, "session/new" ],
            mcpTokensOf @ off,
            acpWindowGet[ noHTTP, "Status" ],
            mcpServersOf[ noHTTPLog, "session/new" ]
        }
    ],
    Missing[ "TestSkipped" ] | { "Ready", { { } }, { }, "Ready", { { } } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-NoServer"
]

(* A command line that runs another program than OpenCode's (here env, starting the mock agent) gets no server and no
   token with the default setting, since the "ask" rules might not reach the agent; with "ACPMCPServer" -> True it
   does (other agents than OpenCode get it with the default setting whatever their command line) *)
VerificationTest[
    ifMCPAgent @ With[ { env = SelectFirst[ { "/usr/bin/env", "/bin/env" }, FileExistsQ, None ] },
        If[ env === None,
            Missing[ "NoEnv" ],
            Module[ { commandLine, auto, autoLog, explicit, explicitLog },
                commandLine = Function[ log,
                    {
                        env, $mcpPython, $mcpMockScript, "--log", log, "--scenario-dir", $mcpScenarioDir,
                        "--idle-timeout", "120", "--max-lifetime", "600"
                    }
                ];
                autoLog = mcpNewLog[ ];
                auto    = mcpWindow[ <| "ACPAgentCommandLine" -> commandLine @ autoLog |>, "Agent" -> "OpenCode" ];
                mcpConnect @ auto;
                explicitLog = mcpNewLog[ ];
                explicit    = mcpWindow[ <| "ACPAgentCommandLine" -> commandLine @ explicitLog, "ACPMCPServer" -> True |> ];
                mcpConnect @ explicit;
                {
                    acpWindowGet[ auto, "Status" ],
                    mcpServersOf[ autoLog, "session/new" ],
                    mcpTokensOf @ auto,
                    acpWindowGet[ explicit, "Status" ],
                    mcpServersOf[ explicitLog, "session/new" ],
                    Length @ mcpTokensOf @ explicit
                }
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | Missing[ "NoEnv" ] | { "Ready", { { } }, { }, "Ready", { { $mcpEntryPattern } }, 1 },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-CommandLine"
]

(* A window that connects while a Chatbook evaluation runs on the main link (withChatState is Blocked to # & here, as
   while a chat waits for its answer) starts no server and no agent until that evaluation is done; then it connects,
   and its session gets the server *)
VerificationTest[
    ifMCPAgent @ Module[ { w, t0 = AbsoluteTime[ ], during },
        acpMCPStopServer[ ];
        w = mcpWindow[ <| |> ];
        during = Block[ { Wolfram`Chatbook`Common`withChatState = # & },
            acpEnsureConnected @ w;
            mcpWait[ Length @ mcpLogSince[ t0, "ConnectDeferred" ] >= 3, 10 ];
            { acpWindowGet[ w, "Status" ], acpWindowGet[ w, "Connection" ], acpMCPServer[ ] }
        ];
        mcpWait[ acpWindowGet[ w, "Status" ] === "Ready" ];
        {
            during,
            acpWindowGet[ w, "Status" ],
            Length @ mcpLogSince[ t0, "MCPServerStarted" ],
            mcpServersOf[ mcpLastLog[ ], "session/new" ]
        }
    ],
    Missing[ "TestSkipped" ] | { { "Connecting", None, None }, "Ready", 1, { { $mcpEntryPattern } } },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Agent-WaitsForChatbookEvaluation"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    Scan[ acpDisconnect[ #, "TestCleanup" ] &, $mcpWindows ];
    If[ TrueQ @ $mcpAgentTestsQ, mcpWait[ Replace[ Quiet @ acpLink[ "ACPConnections" ][ ], Except[ _List ] -> { } ] === { } ] ];
    Scan[ acpWindowDrop, $mcpWindows ];
    acpMCPStopServer[ ];
    Wolfram`Chatbook`ACP`MCP`Private`mcpHousekeeping[ ];
    KeyDropFrom[ $acpAgents, "MockMCPAgent" ];
    KeyValueMap[
        If[ acpPersistedSetting[ #1 ] =!= #2, acpSetPersistedSetting[ #1, Replace[ #2, _Missing -> Inherited ] ] ] &,
        $mcpSavedPersisted
    ];
    If[ TrueQ @ $mcpSetAgentToolsEnv, SetEnvironment[ "AGENTTOOLS_DIRECTORY" -> None ] ];
    If[ TrueQ @ $mcpSetACPLinkEnv, SetEnvironment[ "ACPLINK_DIRECTORY" -> None ] ];
    $acpAssumeWindowsOpen = $mcpSavedAssumeOpen;
    $acpLLMKitEnabled     = $mcpSavedLLMKit;
    Wolfram`Chatbook`ACP`MCP`Private`$documentationState = $mcpSavedDocumentationState;
    $acpAgentsFile = $mcpSavedAgentsFile;
    Quiet @ DeleteDirectory[ $mcpScratch, DeleteContents -> True ];
    {
        acpMCPServer[ ],
        Wolfram`Chatbook`ACP`MCP`Private`$mcpTokens,
        Wolfram`Chatbook`ACP`MCP`Private`$mcpQueue,
        AssociationMap[ acpPersistedSetting, Keys @ $mcpSavedPersisted ] === $mcpSavedPersisted
    },
    { None, <| |>, { }, True },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-Cleanup"
]

(* Isolated code swallows messages and failures into the debug log: nothing unexpected may have been logged (the
   queue tests throw $mcpTestThrow on purpose, and ACPMCP-Queue-TokenNotInStack fails mcpFailingCall internally, which
   gives a message) *)
VerificationTest[
    Select[
        mcpDebugLog[ ],
        And[
            #[ "Time" ] >= $acpLogStart,
            MemberQ[ { "Message", "Uncaught", "FinalCellFailed", "FinalCellFallback", "FinishedFormattingFallback" }, #[ "Where" ] ],
            ! MatchQ[ #[ "Data" ], KeyValuePattern[ "Value" -> $mcpTestThrow ] ],
            FreeQ[ #[ "Data" ], mcpFailingCall ]
        ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ACPMCP-DebugLog"
]

(* :!CodeAnalysis::EndBlock:: *)
