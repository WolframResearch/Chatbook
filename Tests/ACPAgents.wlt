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
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* Tests for the agents of the ACP window (see docs/acp-window.md, "Agents"): AgentConfig.wl (definitions, the
   configuration file, status, the form fields), the command lines of the built-in and custom agents (Agents.wl), and
   what other agents than OpenCode need from Connection.wl, Transcript.wl, Sessions.wl and UI.wl (instructions, tool
   names, session folders, switching). No front end and no agent processes; the configuration is the tests' own file. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-LoadACPContext"
]

VerificationTest[
    (* CI runs every test file in one kernel and one context: helpers that other test files define too are cleared
       first, so that none of their definitions is used here *)
    ClearAll[ agentsEnv, makeProgram, resetConfig, switchWindow, withSwitchMocks ];

    $agentsScratch = CreateDirectory[ ];
    (* The configuration of the tests, not the developer's; restored by ACPAgents-Cleanup *)
    $acpAgentsFile = FileNameJoin @ { $agentsScratch, "Agents.wl" };

    (* Forgets the configuration that was read (and the status of the agents), so the file is read again *)
    resetConfig[ ] := (Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None; acpRefreshAgentStatus[ ]);

    makeProgram[ path_String ] := (
        Quiet @ CreateDirectory[ DirectoryName @ path, CreateIntermediateDirectories -> True ];
        Export[ path, "", "Text" ];
        path
    );

    (* A program lookup environment (acpFindProgram) of Windows, also on other systems: only file names matter *)
    agentsEnv[ path_String, localAppData_: None ] := <|
        "PATH"            -> path,
        "HomeDirectory"   -> None,
        "LocalAppData"    -> localAppData,
        "OperatingSystem" -> "Windows"
    |>;

    $customID  = "Custom-0123456789ab";
    $customID2 = "Custom-ba9876543210";
    $agentsSSH   = Wolfram`Chatbook`Common`acpSSHSettings[ "u@devbox" ];

    resetConfig[ ];
    { FileExistsQ @ $acpAgentsFile, AssociationQ @ $agentsSSH },
    { False, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Registry*)

(* The built-in agents in menu order (definitions that tests add to $acpAgents are not listed); OpenCode is the only
   one whose "Always allow" the permission panel explains; an unknown agent is a Failure, named by its ID *)
VerificationTest[
    Block[ { $acpAgents = <| $acpAgents, "MockOther" -> <| "Name" -> "Mock", "Executable" -> "mock" |> |> },
        {
            acpAgentIDs[ ],
            MatchQ[ Lookup[ acpAgentDefinition @ #, { "Name", "Executable", "InstallURL", "SignInCommand", "Icon" } ], { __String } ] & /@ acpAgentIDs[ ],
            TrueQ @ acpAgentProperty[ #, "AlwaysScopeHint" ] & /@ acpAgentIDs[ ],
            acpAgentDefinition[ "NoSuchAgent" ],
            acpAgentProperty[ "NoSuchAgent", "InstallURL" ],
            acpAgentDisplayName[ "NoSuchAgent" ]
        }
    ],
    {
        { "OpenCode", "Antigravity", "Claude", "Codex" },
        { True, True, True, True },
        { True, False, False, False },
        Failure[ "UnknownAgent", KeyValuePattern @ { "Agent" -> "NoSuchAgent", "MessageTemplate" -> "Unknown agent: NoSuchAgent." } ],
        None,
        "NoSuchAgent"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Registry"
]

(* The window's agent name: the name stored when it connected, else the definition's, else the default agent's *)
VerificationTest[
    {
        acpWindowAgentName @ <| "Agent" -> "Claude", "AgentInfo" -> <| "Name" -> "Claude (connected)" |> |>,
        acpWindowAgentName @ <| "Agent" -> "Codex", "AgentInfo" -> None |>,
        acpWindowAgentName @ <| "AgentInfo" -> None |>,
        acpWindowAgentName @ Missing[ "NotFound" ]
    },
    { "Claude (connected)", "Codex", "OpenCode", "OpenCode" },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-WindowAgentName"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration File*)

(* A custom agent and a built-in agent's own command line and environment are written to the file and read back from
   it; custom agents are listed after the built-in ones, by name (case-insensitively) *)
VerificationTest[
    Module[ { custom, custom2, override, written },
        custom   = <| "Name" -> "Zeta agent \:00e9", "Command" -> { "/opt/zeta/bin/zeta", "--acp" }, "Environment" -> <| "ZETA_KEY" -> "z" |> |>;
        custom2  = <| "Name" -> "alpha", "Command" -> { "alpha-acp" }, "Remote" -> $agentsSSH |>;
        override = <| "Command" -> { "C:\\tools\\claude-agent-acp.cmd", "--verbose" }, "Environment" -> <| "CLAUDE_X" -> "1" |> |>;
        written  = {
            acpSetAgentConfigEntry[ $customID, custom ],
            acpSetAgentConfigEntry[ $customID2, custom2 ],
            acpSetAgentConfigEntry[ "Claude", override ]
        };
        resetConfig[ ];
        {
            written === { custom, custom2, override },
            FileNames[ "*", $agentsScratch ] === { $acpAgentsFile }, (* no temporary file is left *)
            acpAgentIDs[ ],
            acpAgentConfigEntry /@ { $customID, $customID2, "Claude", "Codex" } === { custom, custom2, override, None },
            acpAgentDisplayName @ $customID,
            KeyTake[ acpAgentDefinition @ $customID, { "Name", "Executable", "Arguments", "Variables", "InstallURL" } ],
            KeyTake[ acpAgentDefinition @ "Claude", { "Executable", "Arguments", "InstallURL", "SignInCommand" } ],
            Lookup[ acpAgentDefinition[ "Claude" ][ "Environment" ], "CLAUDE_X" ],
            acpAgentRemoteSSH /@ { $customID, $customID2, "Claude" } === { None, $agentsSSH, None }
        }
    ],
    {
        True,
        True,
        { "OpenCode", "Antigravity", "Claude", "Codex", $customID2, $customID },
        True,
        "Zeta agent \:00e9",
        <|
            "Name"       -> "Zeta agent \:00e9",
            "Executable" -> "/opt/zeta/bin/zeta",
            "Arguments"  -> { "--acp" },
            "Variables"  -> <| "ZETA_KEY" -> "z" |>,
            "InstallURL" -> None
        |>,
        (* a configured command line names its program in errors: no install URL *)
        <| "Executable" -> "C:\\tools\\claude-agent-acp.cmd", "Arguments" -> { "--verbose" }, "InstallURL" -> None, "SignInCommand" -> "claude" |>,
        "1",
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Config-RoundTrip"
]

(* Removing a custom agent forgets it; removing a built-in agent's entry gives it its own command line back *)
VerificationTest[
    {
        acpRemoveAgentConfigEntry @ $customID2,
        acpRemoveAgentConfigEntry @ "Claude",
        acpRemoveAgentConfigEntry @ "Codex", (* nothing to remove *)
        acpAgentIDs[ ],
        acpAgentDefinition[ $customID2 ],
        Lookup[ acpAgentDefinition @ "Claude", { "Executable", "InstallURL" } ]
    },
    {
        Null,
        Null,
        Null,
        { "OpenCode", "Antigravity", "Claude", "Codex", $customID },
        Failure[ "UnknownAgent", _ ],
        { "claude-agent-acp", "https://www.npmjs.com/package/@agentclientprotocol/claude-agent-acp" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Config-Remove"
]

(* Entries that can't be stored: a custom agent without a name or command, with a name of more than one line, an
   unknown key, an environment variable with a line break in its value or a name that is no shell name, SSH settings
   that are not canonical; a built-in agent's entry with other keys than "Command" and "Environment"; an ID that is no
   agent *)
VerificationTest[
    Module[ { ok = <| "Name" -> "A", "Command" -> { "a" } |> },
        {
            acpValidAgentEntryQ[ $customID2, ok ],
            acpValidAgentEntryQ[ $customID2, KeyDrop[ ok, "Name" ] ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Command" -> { } |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Name" -> "A\nB" |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Name" -> StringRepeat[ "x", 81 ] |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Other" -> 1 |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Environment" -> <| "K" -> "a\nb" |> |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Environment" -> <| "1K" -> "v" |> |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Remote" -> "u@devbox" |> ],
            acpValidAgentEntryQ[ $customID2, <| ok, "Remote" -> $agentsSSH, "Icon" -> <| "PNG" -> "iVBORw0KGgo=" |> |> ],
            acpValidAgentEntryQ[ "Codex", <| "Command" -> { "codex-acp" } |> ],
            acpValidAgentEntryQ[ "Codex", <| "Name" -> "Mine", "Command" -> { "codex-acp" } |> ],
            acpValidAgentEntryQ[ "Codex", <| |> ],
            acpValidAgentEntryQ[ "Custom-xyz", ok ],
            acpSetAgentConfigEntry[ $customID2, KeyDrop[ ok, "Command" ] ],
            acpAgentIDs[ ]
        }
    ],
    {
        True, False, False, False, False, False, False, False, False, True,
        True, False, False, False,
        Failure[ "InvalidAgentEntry", KeyValuePattern[ "Agent" -> $customID2 ] ],
        { "OpenCode", "Antigravity", "Claude", "Codex", $customID }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Config-Validation"
]

(* The file is data: one with anything that would be evaluated counts as empty (and is not evaluated), as does one of
   another version; invalid entries are left out *)
VerificationTest[
    Module[ { write, ids },
        write = Function[ text, Export[ $acpAgentsFile, text, "Text" ]; resetConfig[ ]; acpAgentIDs[ ] ];
        ids = {
            write[ "<|\"Version\" -> 1, \"Agents\" -> <|\"" <> $customID <> "\" -> <|\"Name\" -> ($agentsPwned = \"x\"), \"Command\" -> {\"a\"}|>|>|>" ],
            write[ "<|\"Version\" -> 2, \"Agents\" -> <|\"" <> $customID <> "\" -> <|\"Name\" -> \"x\", \"Command\" -> {\"a\"}|>|>|>" ],
            write[ "<|\"Version\" -> 1, \"Agents\" -> <|\"" <> $customID <> "\" -> <|\"Name\" -> \"x\", \"Command\" -> {\"a\"}|>, \"" <> $customID2 <> "\" -> <|\"Name\" -> \"y\"|>|>|>" ],
            write[ "<|\"Version\" -> 1, " ],
            write[ "1; 2" ]
        };
        { ids, ValueQ @ Wolfram`Chatbook`ACP`AgentConfig`Data`$agentsPwned }
    ],
    {
        {
            { "OpenCode", "Antigravity", "Claude", "Codex" },
            { "OpenCode", "Antigravity", "Claude", "Codex" },
            { "OpenCode", "Antigravity", "Claude", "Codex", $customID },
            { "OpenCode", "Antigravity", "Claude", "Codex" },
            { "OpenCode", "Antigravity", "Claude", "Codex" }
        },
        False
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Config-DataOnly"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Status*)

(* "Ready" when the program exists ("Configured": the configuration's, "Detected": found on this computer), else
   "NotSetUp"; a remote custom agent is "Remote" (its program is on the host); cached until acpRefreshAgentStatus *)
VerificationTest[
    Module[ { program, missing, before, after },
        program = makeProgram @ FileNameJoin @ { $agentsScratch, "bin", "zeta-acp.exe" };
        missing = FileNameJoin @ { $agentsScratch, "bin", "missing-acp.exe" };
        acpSetAgentConfigEntry[ $customID, <| "Name" -> "Zeta", "Command" -> { program } |> ];
        acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Remote", "Command" -> { "/srv/bin/agent", "acp" }, "Remote" -> $agentsSSH |> ];
        acpSetAgentConfigEntry[ "Codex", <| "Command" -> { missing } |> ];
        before = acpAgentStatus /@ { $customID, $customID2, "Codex", "Custom-000000000000" };
        makeProgram @ missing;
        after = { acpAgentStatus[ "Codex" ], acpRefreshAgentStatus[ ]; acpAgentStatus[ "Codex" ] };
        { before, after }
    ],
    {
        {
            <| "State" -> "Ready", "Path" -> _String, "Detail" -> "Configured" |>,
            <| "State" -> "Remote", "Path" -> "/srv/bin/agent", "Detail" -> "Remote" |>,
            <| "State" -> "NotSetUp", "Path" -> None, "Detail" -> "Missing" |>,
            <| "State" -> "NotSetUp", "Path" -> None, "Detail" -> "Unknown" |>
        },
        {
            <| "State" -> "NotSetUp", "Path" -> None, "Detail" -> "Missing" |>,
            <| "State" -> "Ready", "Path" -> _String, "Detail" -> "Configured" |>
        }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Status"
]

(* Every write of the configuration bumps the change symbol that views of the agents track *)
VerificationTest[
    Module[ { symbol = acpAgentsSymbol[ ], before },
        before = ReleaseHold @ symbol;
        acpRemoveAgentConfigEntry @ "Codex";
        { MatchQ[ symbol, HoldComplete[ _Symbol ] ], ReleaseHold @ symbol === before + 1 }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-ChangeSymbol"
]

(* The Agents window's check (acpRefreshAgentStatus) bumps the change symbol when a status changed, e.g. a program that
   was installed outside Chatbook, so that open toolbars rebuild their agent menus; a check that finds no change does
   not *)
VerificationTest[
    Module[ { program, symbol = acpAgentsSymbol[ ], before, changes = { }, states = { } },
        program = FileNameJoin @ { $agentsScratch, "bin", "late-acp.exe" };
        acpSetAgentConfigEntry[ $customID, <| "Name" -> "Late", "Command" -> { program } |> ];
        AppendTo[ states, acpAgentStatus[ $customID ][ "State" ] ];
        before = ReleaseHold @ symbol;
        acpRefreshAgentStatus[ ];
        AppendTo[ changes, ReleaseHold @ symbol - before ];
        makeProgram @ program;
        acpRefreshAgentStatus[ ];
        AppendTo[ changes, ReleaseHold @ symbol - before ];
        AppendTo[ states, acpAgentStatus[ $customID ][ "State" ] ];
        { states, changes }
    ],
    { { "NotSetUp", "Ready" }, { 0, 1 } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-StatusRecheck"
]

(* The decoded icons of custom agents (AgentIcons.wl) are kept for the agents that exist: writing the configuration
   drops a removed agent's icon, and a new icon is shown at once *)
VerificationTest[
    Block[ { Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons = <| |> },
        Module[ { icon, color, keys = { } },
            icon  = acpImportAgentIcon @ Export[ FileNameJoin @ { $agentsScratch, # <> ".png" }, Image @ ConstantArray[ #2, { 8, 8 } ] ] &;
            (* the color of the icon's first pixel (RGBA bytes) *)
            color = Most @ First @ Cases[ First @ acpAgentIcon[ #, 16 ], RasterBox[ data_, ___ ] :> Normal[ data ][[ 1, 1 ]], Infinity ] &;
            acpSetAgentConfigEntry[ $customID, <| "Name" -> "Red", "Command" -> { "red" }, "Icon" -> icon[ "red", { 1, 0, 0 } ] |> ];
            acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Green", "Command" -> { "green" }, "Icon" -> icon[ "green", { 0, 1, 0 } ] |> ];
            acpAgentIcon[ #, 16 ] & /@ { $customID, $customID2 };
            AppendTo[ keys, Sort @ Keys @ Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons ];
            acpRemoveAgentConfigEntry @ $customID;
            AppendTo[ keys, Keys @ Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons ];
            acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Green", "Command" -> { "green" }, "Icon" -> icon[ "blue", { 0, 0, 1 } ] |> ];
            { keys, color @ $customID2 }
        ]
    ],
    { { Sort @ { $customID, $customID2 }, { $customID2 } }, { 0, 0, 255 } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-IconCache"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Form Fields*)
VerificationTest[
    {
        acpParseArguments[ "  --acp   --model=\"big model\" \"\" x\"y z\" " ],
        acpParseArguments[ "" ],
        acpParseArguments[ "--name=\"open" ],
        acpFormatArguments @ { "--acp", "big model", "" },
        acpParseArguments @ acpFormatArguments @ { "a b", "c", "" }
    },
    {
        { "--acp", "--model=big model", "", "xy z" },
        { },
        Failure[ "AgentArgumentsQuote", KeyValuePattern[ "MessageTemplate" -> "A double quote is not closed." ] ],
        "--acp \"big model\" \"\"",
        { "a b", "c", "" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Arguments"
]

(* NAME=value lines: blank lines are ignored, the value is everything after the first "=" (also nothing), a later line
   wins; a bad line is reported by its number, never its text *)
VerificationTest[
    {
        acpParseEnvironment[ "A=1\r\n\n  B=\nC=x=y \nA=2\n" ],
        acpParseEnvironment[ "" ],
        acpParseEnvironment[ "A=1\n\nSECRET value" ],
        acpParseEnvironment[ "1A=x" ],
        acpFormatEnvironment @ <| "A" -> "1", "B" -> "" |>
    },
    {
        <| "A" -> "2", "B" -> "", "C" -> "x=y " |>,
        <| |>,
        Failure[ "AgentEnvironmentLine", KeyValuePattern[ "MessageTemplate" -> _String? (StringStartsQ[ "Line 3 is not NAME=value" ]) ] ],
        Failure[ "AgentEnvironmentLine", KeyValuePattern[ "MessageTemplate" -> _String? (StringStartsQ[ "Line 1 " ]) ] ],
        "A=1\nB="
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Environment"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Command Lines*)

(* The built-in agents' programs are found in PATH (on Windows also as .cmd, npm's shims), Antigravity's also in its
   installer's folder; a missing one is AgentNotFound with the agent's install URL *)
VerificationTest[
    Module[ { bin, local, env },
        resetConfig[ ];
        bin   = FileNameJoin @ { $agentsScratch, "path" };
        local = FileNameJoin @ { $agentsScratch, "LocalAppData" };
        makeProgram @ FileNameJoin @ { bin, "claude-agent-acp.cmd" };
        makeProgram @ FileNameJoin @ { local, "agy", "bin", "agy.exe" };
        env = agentsEnv[ bin, local ];
        {
            acpAgentSpec[ "Claude", <| |>, env ][ "Command" ],
            acpAgentSpec[ "Antigravity", <| |>, env ][ "Command" ],
            acpAgentSpec[ "Antigravity", <| |>, agentsEnv[ bin ] ],
            acpAgentSpec[ "Codex", <| |>, env ]
        }
    ],
    {
        { FileNameJoin @ { $agentsScratch, "path", "claude-agent-acp.cmd" } },
        { FileNameJoin @ { $agentsScratch, "LocalAppData", "agy", "bin", "agy.exe" }, "acp" },
        Failure[ "AgentNotFound", KeyValuePattern @ { "Agent" -> "Antigravity", "Path" -> None, "InstallURL" -> "https://antigravity.google/docs/cli" } ],
        Failure[ "AgentNotFound", KeyValuePattern @ { "Agent" -> "Codex", "Path" -> None, "InstallURL" -> "https://www.npmjs.com/package/@agentclientprotocol/codex-acp" } ]
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Spec-BuiltIn"
]

(* A custom agent runs its command with its variables added to the environment; a configured command line of a
   built-in agent replaces its own, and a missing one is named in the error. A remote window runs a built-in agent's
   own command line on the host (this computer's configuration is not used there), or the window's command line, and
   keeps the agent's own for the example of the errors; a remote custom agent runs its command there with its
   variables, which the launch script exports (their names: SSH.wl's error texts leave out lines that show them) *)
VerificationTest[
    Module[ { bin, program, env, local, override, remote, custom },
        bin     = FileNameJoin @ { $agentsScratch, "path" };
        program = makeProgram @ FileNameJoin @ { $agentsScratch, "custom", "zeta.exe" };
        makeProgram @ FileNameJoin @ { bin, "ssh.exe" };
        env = agentsEnv[ bin ];
        acpSetAgentConfigEntry[ $customID, <| "Name" -> "Zeta", "Command" -> { program, "--acp" }, "Environment" -> <| "ZETA_KEY" -> "secret" |> |> ];
        acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Remote zeta", "Command" -> { "/srv/zeta", "--acp" }, "Environment" -> <| "ZETA_KEY" -> "secret" |>, "Remote" -> $agentsSSH |> ];
        acpSetAgentConfigEntry[ "Codex", <| "Command" -> { FileNameJoin @ { $agentsScratch, "missing.exe" } } |> ];
        local    = acpAgentSpec[ $customID, <| |>, env ];
        override = acpAgentSpec[ "Codex", <| |>, env ];
        remote   = acpAgentSpec[ "Codex", <| "SSHSettings" -> $agentsSSH, "ACPAgentCommandLine" -> { "/srv/codex-acp", "-v" } |>, env ];
        custom   = acpAgentSpec[ $customID2, <| "SSHSettings" -> $agentsSSH |>, env ];
        {
            local[ "Name" ],
            local[ "Command" ],
            Lookup[ local[ "Environment" ], "ZETA_KEY" ],
            override,
            Lookup[ remote[ "Remote" ], { "AgentCommand", "OwnCommand", "InstallURL", "VariableNames" } ],
            Lookup[ acpAgentSpec[ "Codex", <| "SSHSettings" -> $agentsSSH |>, env ][ "Remote" ], "AgentCommand" ],
            Lookup[ custom[ "Remote" ], { "AgentCommand", "OwnCommand", "InstallURL", "VariableNames" } ],
            custom[ "Variables" ]
        }
    ],
    {
        "Zeta",
        { FileNameJoin @ { $agentsScratch, "custom", "zeta.exe" }, "--acp" },
        "secret",
        Failure[ "AgentNotFound", KeyValuePattern @ { "Agent" -> "Codex", "Path" -> FileNameJoin @ { $agentsScratch, "missing.exe" }, "InstallURL" -> None } ],
        { { "/srv/codex-acp", "-v" }, { "codex-acp" }, "https://www.npmjs.com/package/@agentclientprotocol/codex-acp", { } },
        { "codex-acp" },
        { { "/srv/zeta", "--acp" }, { "/srv/zeta", "--acp" }, None, { "ZETA_KEY" } },
        <| "ZETA_KEY" -> "secret" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Spec-Custom"
]

(* A remote window of an agent with an ACP adapter (Claude, Codex) that runs the agent's own command line gets the
   adapter's npm package and program ("AgentSetup", for "Install on <host>"); a window whose command line replaces the
   adapter, OpenCode and custom agents get None *)
VerificationTest[
    Module[ { bin, setup },
        bin = FileNameJoin @ { $agentsScratch, "path" };
        makeProgram @ FileNameJoin @ { bin, "ssh.exe" };
        setup = acpAgentSpec[ #1, <| "SSHSettings" -> $agentsSSH, #2 |>, agentsEnv @ bin ][ "Remote", "AgentSetup" ] &;
        {
            setup[ "Claude", <| |> ],
            setup[ "Codex", <| |> ],
            setup[ "Codex", <| "ACPAgentCommandLine" -> { "/srv/codex-acp" } |> ],
            setup[ "OpenCode", <| |> ],
            setup[ $customID2, <| |> ]
        }
    ],
    {
        <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |>,
        <| "Package" -> "@agentclientprotocol/codex-acp", "Bin" -> "codex-acp" |>,
        None,
        None,
        None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Spec-RemoteSetup"
]

(* The example command line of the advice of a remote AgentNotFound: the agent's own program in its usual install
   folder on the host (the remote spec's "OwnCommand", not the window's command line that was not found) *)
VerificationTest[
    {
        Wolfram`Chatbook`ACP`SSH`Private`remoteExample[ "/home/u", { "opencode", "acp" } ],
        Wolfram`Chatbook`ACP`SSH`Private`remoteExample[ "/home/u", { "claude-agent-acp" } ],
        Wolfram`Chatbook`ACP`SSH`Private`remoteExample[ None, { "/opt/x/agy", "acp" } ],
        Wolfram`Chatbook`ACP`SSH`Private`remoteExample[ "/home/u", None ]
    },
    {
        "{\"/home/u/.opencode/bin/opencode\", \"acp\"}",
        "{\"/home/u/.local/bin/claude-agent-acp\"}",
        "{\"~/.local/bin/agy\", \"acp\"}",
        "{\"/home/u/.opencode/bin/opencode\", \"acp\"}"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-RemoteExample"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Connection Hooks*)

(* The window's instructions go with session/new, load and resume: ACP's systemPrompt if the agent advertises it, else
   Antigravity's _meta; never to a local OpenCode, which has them in its config *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`ACP`Common`acpMCPServersParam  = ({ } &),
            Wolfram`Chatbook`ACP`Common`acpInstructionsText = ("Use Wolfram Language." &)
        },
        Module[ { params, caps, meta },
            params = Wolfram`Chatbook`ACP`Connection`Private`sessionParameters[ #, <| "cwd" -> "/p" |> ] &;
            caps   = <| "sessionCapabilities" -> <| "systemPrompt" -> <| |> |> |>;
            meta   = <| "_meta" -> <| "antigravity" -> <| "systemPrompt" -> <| "append" -> True |> |> |> |>;
            {
                params @ <| "Agent" -> "OpenCode", "Capabilities" -> caps |>,
                params @ <| "Agent" -> "OpenCode", "Capabilities" -> caps, "Settings" -> <| "SSHSettings" -> $agentsSSH |> |>,
                params @ <| "Agent" -> "Claude", "Capabilities" -> caps |>,
                params @ <| "Agent" -> "Antigravity", "Capabilities" -> meta |>,
                params @ <| "Agent" -> "Codex", "Capabilities" -> <| "loadSession" -> True |> |>
            }
        ]
    ],
    {
        <| "cwd" -> "/p", "mcpServers" -> { } |>,
        <| "cwd" -> "/p", "mcpServers" -> { }, "systemPrompt" -> <| "mode" -> "append", "content" -> { <| "type" -> "text", "text" -> "Use Wolfram Language." |> } |> |>,
        <| "cwd" -> "/p", "mcpServers" -> { }, "systemPrompt" -> <| "mode" -> "append", "content" -> { <| "type" -> "text", "text" -> "Use Wolfram Language." |> } |> |>,
        <| "cwd" -> "/p", "mcpServers" -> { }, "_meta" -> <| "antigravity" -> <| "systemPrompt" -> <| "append" -> "Use Wolfram Language." |> |> |> |>,
        <| "cwd" -> "/p", "mcpServers" -> { } |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SessionInstructions"
]

(* "ACPMCPServer" Automatic offers the MCP server to every agent but OpenCode whatever its command line (OpenCode only
   when Chatbook starts its own program) *)
VerificationTest[
    {
        acpMCPEnabledQ[ "Claude", <| |> ],
        acpMCPEnabledQ[ "Claude", <| "ACPAgentCommandLine" -> { "/usr/bin/env", "claude-agent-acp" } |> ],
        acpMCPEnabledQ[ "Claude", <| "ACPMCPServer" -> False |> ],
        acpMCPEnabledQ[ "OpenCode", <| "ACPAgentCommandLine" -> { "/usr/bin/env", "opencode", "acp" } |> ]
    },
    { True, True, False, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-MCPEnabled"
]

(* Without a window command line, the one configured on this computer (the agent's "Command", e.g. from the Agents
   window) decides the same way: with Automatic, OpenCode's own program gets the MCP server and a wrapper (wsl, env)
   doesn't; an entry with only an environment runs the registry's program; the window's command line comes first *)
VerificationTest[
    Module[ { enabled },
        enabled[ entry_, settings_ ] := (acpSetAgentConfigEntry[ "OpenCode", entry ]; acpMCPEnabledQ[ "OpenCode", settings ]);
        WithCleanup[
            {
                enabled[ <| "Command" -> { "wsl", "opencode", "acp" } |>, <| |> ],
                enabled[ <| "Command" -> { "/usr/bin/env", "opencode", "acp" } |>, <| "ACPMCPServer" -> Automatic |> ],
                enabled[ <| "Command" -> { "wsl", "opencode", "acp" } |>, <| "ACPMCPServer" -> True |> ],
                enabled[ <| "Command" -> { "/opt/oc/bin/opencode", "acp", "--print-logs" } |>, <| |> ],
                enabled[ <| "Environment" -> <| "OC_X" -> "1" |> |>, <| |> ],
                enabled[ <| "Command" -> { "wsl", "opencode", "acp" } |>, <| "ACPAgentCommandLine" -> { "/usr/local/bin/opencode", "acp" } |> ],
                enabled[ <| "Command" -> { "/opt/oc/bin/opencode", "acp" } |>, <| "ACPAgentCommandLine" -> { "docker", "run", "oc" } |> ]
            },
            acpRemoveAgentConfigEntry[ "OpenCode" ]
        ]
    ],
    { False, False, True, True, True, True, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-MCPEnabled-ConfiguredCommand"
]

(* Tool names: OpenCode's "name", else the name of an MCP tool in Claude's _meta (its own tools have no name); the
   window's server's tools by Claude's name mcp__<server>__<tool> *)
VerificationTest[
    {
        acpToolCallName @ <| "name" -> "WolframFrontend_write_cells", "_meta" -> <| "claudeCode" -> <| "toolName" -> "mcp__x__y" |> |> |>,
        acpToolCallName @ <| "_meta" -> <| "claudeCode" -> <| "toolName" -> "mcp__WolframFrontend__write_cells" |> |> |>,
        acpToolCallName @ <| "_meta" -> <| "claudeCode" -> <| "toolName" -> "Bash" |> |> |>,
        acpToolCallName @ <| "title" -> "WolframFrontend: write_cells" |>,
        acpNotebookToolName /@ { "mcp__WolframFrontend__write_cells", "WolframFrontend_write_cells", "mcp__github__create_issue", "mcp__WolframFrontend__a.b" },
        acpMCPDisplayName /@ { "mcp__WolframFrontend__write_cells", "mcp__github__create_issue" }
    },
    {
        "WolframFrontend_write_cells",
        "mcp__WolframFrontend__write_cells",
        None,
        None,
        { "write_cells", "write_cells", None, None },
        { "Write Cells", "github: create_issue" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-ToolNames"
]

(* Codex's call of an MCP tool (as codex-acp sent it, 2026-12): the name from its server and tool, the arguments as the input,
   and the text of the result (sent without the mark) as the content *)
VerificationTest[
    Module[ { turn, tool },
        turn = Fold[
            acpApplyUpdate[ #1, #2, 1.0 ][ "Turn" ] &,
            acpNewTurn @ <| "ID" -> "codex", "StartTime" -> 0.0 |>,
            {
                <|
                    "sessionUpdate" -> "tool_call", "toolCallId" -> "exec-1", "kind" -> "execute",
                    "title" -> "WolframFrontend: wolfram_language_evaluator", "status" -> "in_progress",
                    "rawInput" -> <| "server" -> "WolframFrontend", "tool" -> "wolfram_language_evaluator", "arguments" -> <| "code" -> "2^100" |> |>,
                    "_meta" -> <| "is_mcp_tool_call" -> True |>
                |>,
                <|
                    "sessionUpdate" -> "tool_call_update", "toolCallId" -> "exec-1", "status" -> "completed",
                    "rawOutput" -> <|
                        "result" -> <| "content" -> { <| "type" -> "text", "text" -> "Out[3]= 1267650600228229401496703205376" |> }, "structuredContent" -> Null |>,
                        "error" -> Null
                    |>
                |>
            }
        ];
        tool = turn[ "Entities", { "Tool", "exec-1" } ];
        Lookup[ tool, { "RawName", "RawInput", "Content", "Status" } ]
    ],
    {
        "mcp__WolframFrontend__wolfram_language_evaluator",
        <| "code" -> "2^100" |>,
        { <| "type" -> "content", "content" -> <| "type" -> "text", "text" -> "Out[3]= 1267650600228229401496703205376" |> |> },
        "completed"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-CodexMCPToolCall"
]

(* Codex's shell command: the output pieces of _meta.terminal_output_delta become the content when the command ends
   (_meta.terminal_exit, which also gives the exit code); the card is the shell's *)
VerificationTest[
    Module[ { delta, turns, tool },
        delta[ data_ ] := <|
            "sessionUpdate" -> "tool_call_update", "toolCallId" -> "exec-2",
            "_meta" -> <| "terminal_output_delta" -> <| "data" -> data, "terminal_id" -> "exec-2" |> |>
        |>;
        turns = FoldList[
            acpApplyUpdate[ #1, #2, 1.0 ][ "Turn" ] &,
            acpNewTurn @ <| "ID" -> "codex", "StartTime" -> 0.0 |>,
            {
                <|
                    "sessionUpdate" -> "tool_call", "toolCallId" -> "exec-2", "name" -> "exec_command", "kind" -> "execute",
                    "title" -> "dir", "status" -> "in_progress",
                    "content" -> { <| "type" -> "terminal", "terminalId" -> "exec-2" |> },
                    "rawInput" -> <| "command" -> "dir", "cwd" -> "C:\\p" |>
                |>,
                delta[ "notes.md\r\n" ],
                delta[ "1 File(s)\r\n" ],
                <|
                    "sessionUpdate" -> "tool_call_update", "toolCallId" -> "exec-2", "status" -> "completed",
                    "_meta" -> <| "terminal_exit" -> <| "exit_code" -> 0, "signal" -> Null, "terminal_id" -> "exec-2" |> |>
                |>
            }
        ];
        tool = Last[ turns ][ "Entities", { "Tool", "exec-2" } ];
        {
            turns[[ 3 ]][ "Entities", { "Tool", "exec-2" }, "Content" ],
            Lookup[ tool, { "Name", "ExitCode", "Content" } ]
        }
    ],
    {
        { <| "type" -> "terminal", "terminalId" -> "exec-2" |> },
        { "shell", 0, { <| "type" -> "content", "content" -> <| "type" -> "text", "text" -> "notes.md\n1 File(s)\n" |> |> } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-CodexShellOutput"
]

(* Antigravity's call of an MCP tool, its shell command and its file read, in the forms that the rest of the window
   reads; other tool calls are unchanged *)
VerificationTest[
    acpNormalizeToolCall /@ {
        <|
            "toolCallId" -> "call_1", "name" -> "call_mcp_tool", "kind" -> "execute", "title" -> "MCP Tool wolfram_language_evaluator",
            "rawInput" -> <| "Arguments" -> <| "code" -> "Prime[1000]" |>, "ServerName" -> "WolframFrontend", "ToolName" -> "wolfram_language_evaluator" |>
        |>,
        <| "toolCallId" -> "call_2", "name" -> "run_command", "rawInput" -> <| "CommandLine" -> "dir", "WaitMsBeforeAsync" -> 5000, "toolSummary" -> "List directory contents" |> |>,
        <| "toolCallId" -> "call_2", "name" -> "run_command", "status" -> "completed" |>,
        <| "toolCallId" -> "call_3", "name" -> "read_file", "kind" -> "read", "rawInput" -> <| "Path" -> "C:\\p\\notes.md" |> |>,
        <| "toolCallId" -> "t", "name" -> "bash", "rawInput" -> <| "command" -> "ls" |> |>,
        None
    },
    {
        <|
            "toolCallId" -> "call_1", "name" -> "mcp__WolframFrontend__wolfram_language_evaluator", "kind" -> "execute",
            "title" -> "MCP Tool wolfram_language_evaluator", "rawInput" -> <| "code" -> "Prime[1000]" |>
        |>,
        <| "toolCallId" -> "call_2", "name" -> "bash", "rawInput" -> <| "command" -> "dir" |> |>,
        <| "toolCallId" -> "call_2", "name" -> "bash", "status" -> "completed" |>,
        <| "toolCallId" -> "call_3", "name" -> "read", "kind" -> "read", "rawInput" -> <| "filePath" -> "C:\\p\\notes.md" |> |>,
        <| "toolCallId" -> "t", "name" -> "bash", "rawInput" -> <| "command" -> "ls" |> |>,
        None
    },
    TestID -> "ACPAgents-AntigravityToolCalls"
]

(* Antigravity lists the sessions of a Windows folder as /C:/...: on Windows they are the folder's sessions *)
VerificationTest[
    {
        Wolfram`Chatbook`ACP`Sessions`Private`windowsSessionPath /@ { "/C:/Users/u/proj", "/d:", "/C:/", "/home/u/proj", "C:\\x" },
        Lookup[ acpSessionItems[ { <| "sessionId" -> "s1", "cwd" -> "/C:/p" |> }, # ], "Cwd" ] & /@ { True, False }
    },
    {
        { "C:\\Users\\u\\proj", "d:\\", "C:\\", "/home/u/proj", "C:\\x" },
        { { "C:\\p" }, { "/C:/p" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SessionFolders"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Errors And Notices*)

(* Sign-in errors give the agent's sign-in command, or generic advice for an agent without one *)
VerificationTest[
    {
        acpErrorInfo[ -32000, "Authentication required", None, <| "Agent" -> "Codex", "SignIn" -> "codex login" |> ][ "Message" ],
        acpErrorInfo[ -32000, "Authentication required", None, <| "Agent" -> "Zeta" |> ][ "Message" ],
        acpErrorInfo[ -32603, "No models are available", None, <| "Agent" -> "Zeta" |> ][ "Message" ]
    },
    {
        "Codex needs you to sign in: run \"codex login\" in a terminal, then reconnect.",
        "Zeta needs you to sign in. Sign in as its documentation describes, then reconnect.",
        "Zeta has no models available: sign in to a model provider, then reconnect."
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SignInErrors"
]

(* The notices of "Sign in" and "Locate": the agent's sign-in command (with "Copy command"), its install URL, or generic
   texts for a custom agent *)
VerificationTest[
    {
        Wolfram`Chatbook`ACP`UI`Private`signInNotice @ <| "Agent" -> "Claude" |>,
        Wolfram`Chatbook`ACP`UI`Private`signInNotice @ <| "Agent" -> $customID |>,
        Wolfram`Chatbook`ACP`UI`Private`locateAgentNotice @ <| "Agent" -> "Antigravity" |>,
        Wolfram`Chatbook`ACP`UI`Private`locateAgentNotice @ <| "Agent" -> $customID |>
    },
    {
        <| "Text" -> "Run this command in a terminal to sign in to Claude, then reconnect.", "Command" -> "claude" |>,
        "Sign in to Zeta as its documentation describes, then reconnect.",
        "Install Antigravity (https://antigravity.google/docs/cli) or give its command line with the \"ACPAgentCommandLine\" setting, then reconnect.",
        "The program of Zeta was not found: check its command line, then reconnect."
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Notices"
]

(* A remote window's sign-in texts (the error of an error response, the "Sign in" notice) give the agent's
   "RemoteSignInCommand" (Codex's sign-in without a browser), else its "SignInCommand" *)
VerificationTest[
    With[ { remote = <| "Agent" -> #, "Settings" -> <| "SSHSettings" -> $agentsSSH |> |> & },
        {
            acpWindowSignInCommand @ <| "Agent" -> "Codex" |>,
            acpWindowSignInCommand @ remote[ "Codex" ],
            acpWindowSignInCommand @ remote[ "Claude" ],
            acpWindowSignInCommand @ remote[ $customID2 ],
            Wolfram`Chatbook`ACP`UI`Private`signInRemoteNotice @ remote[ "Codex" ],
            Wolfram`Chatbook`ACP`Connection`Private`responseError[
                remote[ "Codex" ],
                <| "Code" -> -32000, "Message" -> "Authentication required", "Data" -> None |>,
                "AgentError"
            ][ "Hint" ]
        }
    ],
    {
        "codex login",
        "codex login --device-auth",
        "claude",
        None,
        <|
            "Text"    -> "The sign-in runs on u@devbox: connect with this command in a terminal, run \"codex login --device-auth\" there, then reconnect.",
            "Command" -> "ssh -l u devbox"
        |>,
        "The sign-in runs on u@devbox: connect with ssh -l u devbox in a terminal, run \"codex login --device-auth\" there, then reconnect."
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SignInRemote"
]

(* A remote window whose ACP adapter is missing on the host (Claude, Codex with their own command line: the context's
   "AgentSetup") names the adapter and offers its install, with the npm command for a manual install; OpenCode's error
   is unchanged *)
VerificationTest[
    Module[ { nonce, stderr, context, error },
        nonce   = "0123456789abcdef";
        stderr  = StringJoin[ "chatbook-acp:", nonce, ":home:/home/u\nchatbook-acp:", nonce, ":error:no-agent:codex-acp\n" ];
        context = <| "Agent" -> "Codex", "SSH" -> $agentsSSH, "Nonce" -> nonce, "Setup" -> True, "OwnCommand" -> { "codex-acp" } |>;
        error   = KeyTake[ acpSSHExitError[ 127, stderr, # ], { "Code", "Message", "Hint", "Actions" } ] &;
        {
            error @ <| context, "AgentSetup" -> <| "Package" -> "@agentclientprotocol/codex-acp", "Bin" -> "codex-acp" |> |>,
            error @ <| context, "Agent" -> "OpenCode", "InstallURL" -> "https://opencode.ai", "OwnCommand" -> { "opencode", "acp" } |>
        }
    ],
    {
        <|
            "Code"    -> "RemoteAgentNotFound",
            "Message" -> "Codex's ACP adapter (codex-acp) is not installed on u@devbox.",
            "Hint"    -> StringJoin[
                "Chatbook can install it into ~/.local on u@devbox with npm (Node.js 22 or newer and npm are needed there).\n\n",
                "To install it yourself, run this on u@devbox: npm install -g --prefix ~/.local @agentclientprotocol/codex-acp"
            ],
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>,
        <|
            "Code"    -> "RemoteAgentNotFound",
            "Message" -> "OpenCode was not found on u@devbox.",
            "Hint"    -> _String? (StringContainsQ[ "\"ACPAgentCommandLine\" setting, for example {\"/home/u/.opencode/bin/opencode\", \"acp\"}" ]),
            "Actions" -> { "Reconnect" }
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-RemoteAdapterNotFound"
]

(* A custom agent that never answers the connection setup may be a program that doesn't speak ACP: the advice of its
   timeout (a local window's "Timeout", a remote window's RemoteTimeout) says so; a built-in agent's doesn't. The
   context of a remote window's errors tells which it is (only until the agent answered initialize). *)
VerificationTest[
    Module[ { nonce, stderr, timeout },
        nonce   = "0123456789abcdef";
        stderr  = "chatbook-acp:" <> nonce <> ":home:/home/u\n";
        timeout = Lookup[ acpSSHTimeoutError[ stderr, <| "Agent" -> #1, "SSH" -> $agentsSSH, "Nonce" -> nonce, "CustomAgent" -> #2 |> ], { "Code", "Hint" } ] &;
        {
            acpErrorInfo[ "Timeout", None, None, <| "Agent" -> "Zeta", "CustomAgent" -> True |> ][ "Hint" ],
            acpErrorInfo[ "Timeout", None, None, <| "Agent" -> "Codex", "CustomAgent" -> False |> ][ "Hint" ],
            timeout[ "Zeta", True ],
            timeout[ "Codex", False ],
            Lookup[
                Wolfram`Chatbook`ACP`Connection`Private`remoteErrorContext[
                    <| "Agent" -> $customID2, "Settings" -> <| "SSHSettings" -> $agentsSSH |>, "Remote" -> <| "AgentSetup" -> None |> |>,
                    True
                ],
                { "CustomAgent", "AgentSetup" }
            ],
            (* once the agent answered initialize, its timeout is not that of a program that doesn't speak ACP *)
            Lookup[
                Wolfram`Chatbook`ACP`Connection`Private`remoteErrorContext[
                    <| "Agent" -> $customID2, "Capabilities" -> <| |>, "Settings" -> <| "SSHSettings" -> $agentsSSH |> |>,
                    True
                ],
                "CustomAgent"
            ]
        }
    ],
    {
        "Check that the program speaks ACP (the Agent Client Protocol): a program that isn't an ACP agent never answers.",
        None,
        { "RemoteTimeout", "Check that the program speaks ACP (the Agent Client Protocol): a program that isn't an ACP agent never answers." },
        { "RemoteTimeout", None },
        { True, None },
        False
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-CustomAgentTimeout"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Switching*)

(* The agent of a new window: "ACPAgent", else the last agent if it is still known, else OpenCode; the agent brings
   its host unless the settings give one (this computer for a built-in agent) *)
VerificationTest[
    Block[ { $FrontEnd = Null, Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings = <| |> },
        acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Remote", "Command" -> { "agent" }, "Remote" -> $agentsSSH |> ];
        {
            Wolfram`Chatbook`ACP`UI`Private`acpSettingsAgent[ <| "ACPAgent" -> "Codex" |> ],
            Wolfram`Chatbook`ACP`UI`Private`acpSettingsAgent[ <| |> ],
            acpSetPersistedSetting[ "LastAgent", "Claude" ];
            Wolfram`Chatbook`ACP`UI`Private`acpSettingsAgent[ <| "ACPAgent" -> Automatic |> ],
            acpSetPersistedSetting[ "LastAgent", "Custom-000000000000" ];
            Wolfram`Chatbook`ACP`UI`Private`acpSettingsAgent[ <| |> ],
            Wolfram`Chatbook`ACP`UI`Private`agentHostSettings[ <| "ProjectDirectory" -> "~/p" |>, "Claude" ],
            Wolfram`Chatbook`ACP`UI`Private`agentHostSettings[ <| |>, $customID2 ] === <| "SSHSettings" -> $agentsSSH |>,
            Wolfram`Chatbook`ACP`UI`Private`agentHostSettings[ <| |>, $customID ],
            Wolfram`Chatbook`ACP`UI`Private`agentHostSettings[ <| "SSHSettings" -> None |>, $customID2 ]
        }
    ],
    {
        "Codex",
        "OpenCode",
        "Claude",
        "OpenCode",
        <| "ProjectDirectory" -> "~/p", "SSHSettings" -> None |>,
        True,
        <| "SSHSettings" -> None |>,
        <| "SSHSettings" -> None |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-NewWindowAgent"
]

VerificationTest[
    switchWindow[ rules___ ] := <|
        Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ $agentsNB, $agentsScratch, "OpenCode", <| "ACPAgentCommandLine" -> "/opt/oc" |> ],
        "Status" -> "Ready",
        rules
    |>;
    $agentsNB = NotebookObject[ "acp-agents-test-notebook" ];
    (* The state of one window; what a switch does to the front end and the connection is logged *)
    withSwitchMocks // Attributes = { HoldFirst };
    withSwitchMocks[ eval_, window_Association ] := Block[
        {
            $FrontEnd = Null,
            Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings = <| |>,
            Wolfram`Chatbook`ACP`Common`$acpWindows           = <| $agentsNB -> window |>,
            Wolfram`Chatbook`ACP`State`Private`$symbols       = <| |>,
            Wolfram`Chatbook`ACP`State`Private`$dirty         = <| |>,
            Wolfram`Chatbook`ACP`Common`acpEnsurePublisher    = Null &,
            Wolfram`Chatbook`ACP`Common`acpCheckSession       = True &,
            Wolfram`Chatbook`ACP`Common`acpFESet              = (AppendTo[ $switchLog, { "FESet", #2, #3 } ]; #3) &,
            Wolfram`Chatbook`ACP`Common`acpEnsureConnected    = (AppendTo[ $switchLog, { "EnsureConnected" } ]; Null) &,
            Wolfram`Chatbook`ACP`Common`acpReconnect          = (AppendTo[ $switchLog, { "Reconnect" } ]; Null) &,
            Wolfram`Chatbook`ACP`UI`Private`acpNewChatIn      = (AppendTo[ $switchLog, { "NewChatIn", #2 } ]; Null) &,
            Wolfram`Chatbook`ACP`UI`Private`acpReattachInputField = (AppendTo[ $switchLog, { "Reattach" } ]; Null) &,
            $switchLog = { }
        },
        eval
    ];
    { AssociationQ @ switchWindow[ ], switchWindow[ ][ "Agent" ] },
    { True, "OpenCode" },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SwitchDefinitions"
]

(* Another agent is a new chat in the same folder (the old agent's command line and model are dropped, its name too
   until the new agent connects); its icon and the agent of new windows follow; the same agent again only makes sure
   the window is connected *)
VerificationTest[
    withSwitchMocks[
        Module[ { first },
            acpSwitchAgent[ $agentsNB, "Claude" ];
            first = {
                Lookup[ acpWindowGet @ $agentsNB, { "Agent", "AgentInfo" } ],
                KeySort @ acpWindowGet[ $agentsNB, "Settings" ],
                $switchLog,
                acpPersistedSetting[ "LastAgent" ]
            };
            $switchLog = { };
            acpSwitchAgent[ $agentsNB, "Claude" ];
            acpSwitchAgent[ $agentsNB, "NoSuchAgent" ];
            { first, $switchLog }
        ],
        switchWindow[ "AgentInfo" -> <| "Name" -> "OpenCode", "Version" -> "2.5" |> ]
    ],
    {
        {
            { "Claude", None },
            <| "ACPAgent" -> "Claude", "ACPAgentCommandLine" -> Automatic, "ACPModel" -> Automatic, "SSHSettings" -> None |>,
            {
                { "FESet", "Settings", _ },
                { "FESet", "Agent", "Claude" },
                { "FESet", "AgentIcon", _ },
                { "NewChatIn", $agentsScratch },
                { "Reattach" },
                { "EnsureConnected" }
            },
            "Claude"
        },
        { { "EnsureConnected" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Switch"
]

(* The window's own agent changes no settings also in a window without an explicit "ACPAgent" setting (any window
   opened without one): the input field is not attached again, the settings, the icon and the last agent are not
   written, and the window is only made sure to be connected *)
VerificationTest[
    withSwitchMocks[
        acpSwitchAgent[ $agentsNB, "OpenCode" ];
        {
            $switchLog,
            acpWindowGet[ $agentsNB, "Settings" ],
            Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings
        },
        switchWindow[ ]
    ],
    { { { "EnsureConnected" } }, <| "ACPAgentCommandLine" -> "/opt/oc" |>, <| |> },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SwitchSameAgent"
]

(* Refused while the agent works or a session loads: a notice, and nothing else changes *)
VerificationTest[
    withSwitchMocks[
        acpSwitchAgent[ $agentsNB, "Codex" ];
        { acpWindowGet[ $agentsNB, "Agent" ], acpWindowGet[ $agentsNB, "Notice" ], Cases[ $switchLog, { "NewChatIn" | "FESet", ___ } ] },
        switchWindow[ "Status" -> "Running", "CurrentTurn" -> "turn-1" ]
    ],
    { "OpenCode", "The agent can't be changed while it is working.", { } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-SwitchWhileRunning"
]

(* ShowNotebookAssistance's plan: another agent on the same host is a new chat in the window's folder (or the given
   one); a custom agent of another host is a switch of host (a new chat there) *)
VerificationTest[
    Block[ { $FrontEnd = Null, Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings = <| |> },
        KeyTake[ #, { "NewChat", "Switch", "Directory", "Notices" } ] & /@ {
            Wolfram`Chatbook`ACP`UI`Private`acpReusePlan[ None, switchWindow[ ], <| "ACPAgent" -> "Codex" |> ],
            Wolfram`Chatbook`ACP`UI`Private`acpReusePlan[ None, switchWindow[ ], <| "ACPAgent" -> "OpenCode" |> ],
            Wolfram`Chatbook`ACP`UI`Private`acpReusePlan[ None, switchWindow[ ], <| "ACPAgent" -> $customID2 |> ],
            Wolfram`Chatbook`ACP`UI`Private`acpReusePlan[ None, switchWindow[ "Restore" -> <| "Stage" -> "Loading" |> ], <| "ACPAgent" -> "Codex" |> ]
        }
    ],
    {
        <| "NewChat" -> True, "Switch" -> False, "Directory" -> $agentsScratch, "Notices" -> { } |>,
        <| "NewChat" -> False, "Switch" -> False, "Directory" -> None, "Notices" -> { } |>,
        <| "NewChat" -> False, "Switch" -> True, "Directory" -> None, "Notices" -> { } |>,
        <| "NewChat" -> False, "Switch" -> False, "Directory" -> None, "Notices" -> { "The agent can't be changed while a session is loading." } |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-ReusePlan"
]

(* A built-in agent runs on this computer unless the call gives "SSHSettings": in a remote window it is a switch to
   this computer, into the agent's last folder there if it still exists, else this computer's default folder (None
   here: the tests have no front end preferences and no source notebook). A switch of host opens the agent's last
   folder on the new host (also a switch by "SSHSettings": the window's agent's); the same host keeps the window's
   folder. *)
VerificationTest[
    Block[ { $FrontEnd = Null, Wolfram`Chatbook`ACP`Agents`Private`$headlessSettings = <| |> },
        Module[ { plan, remote, codexDir, customKey },
            plan      = KeyTake[ Wolfram`Chatbook`ACP`UI`Private`acpReusePlan[ None, ##2 ], { "Switch", "Directory" } ] &;
            remote    = switchWindow[ "ProjectDirectory" -> "/srv/p", "Settings" -> <| "SSHSettings" -> $agentsSSH |> ];
            codexDir  = CreateDirectory @ FileNameJoin @ { $agentsScratch, "codex-folder" };
            customKey = acpLastProjectDirectoryKey[ $agentsSSH, $customID2 ];
            acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Remote", "Command" -> { "agent" }, "Remote" -> $agentsSSH |> ];
            {
                plan[ None, remote, <| "ACPAgent" -> "Codex" |> ],
                acpSetPersistedSetting[ acpLastProjectDirectoryKey[ None, "Codex" ], codexDir ];
                plan[ None, remote, <| "ACPAgent" -> "Codex" |> ],
                acpSetPersistedSetting[ acpLastProjectDirectoryKey[ None, "Codex" ], FileNameJoin @ { $agentsScratch, "gone" } ];
                plan[ None, remote, <| "ACPAgent" -> "Codex" |> ],
                (* explicit "SSHSettings" keep a built-in agent on the host *)
                plan[ None, remote, <| "ACPAgent" -> "Codex", "SSHSettings" -> $agentsSSH |> ],
                (* a custom agent of the window's host: the same folder *)
                acpSetPersistedSetting[ customKey, "/srv/custom" ];
                plan[ None, remote, <| "ACPAgent" -> $customID2 |> ],
                (* to its host from this computer: its last folder there *)
                plan[ None, switchWindow[ ], <| "ACPAgent" -> $customID2 |> ],
                (* from another host that was never reached: also its last folder (the old host's folder is only kept
                   for a host that the call gives) *)
                plan[
                    None,
                    switchWindow[
                        "ProjectDirectory" -> "/srv/p",
                        "Settings"         -> <| "SSHSettings" -> Wolfram`Chatbook`Common`acpSSHSettings[ "u@otherbox" ] |>
                    ],
                    <| "ACPAgent" -> $customID2 |>
                ],
                (* a switch of host by the call: the window's agent's last folder on the new host *)
                acpSetPersistedSetting[ acpLastProjectDirectoryKey[ None, "OpenCode" ], codexDir ];
                plan[ None, remote, <| "SSHSettings" -> None |> ],
                customKey
            }
        ]
    ],
    {
        <| "Switch" -> True, "Directory" -> None |>,
        <| "Switch" -> True, "Directory" -> _String? (FileNameTake[ # ] === "codex-folder" &) |>,
        <| "Switch" -> True, "Directory" -> None |>,
        <| "Switch" -> False, "Directory" -> "/srv/p" |>,
        <| "Switch" -> False, "Directory" -> "/srv/p" |>,
        <| "Switch" -> True, "Directory" -> "/srv/custom" |>,
        <| "Switch" -> True, "Directory" -> "/srv/custom" |>,
        <| "Switch" -> True, "Directory" -> _String? (FileNameTake[ # ] === "codex-folder" &) |>,
        { "SSH", "u@devbox", "AgentProjectDirectories", $customID2 }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-ReusePlan-AgentHost"
]

(* An unknown agent is an invalid setting of ShowNotebookAssistance (custom agents are this computer's configuration) *)
VerificationTest[
    ShowNotebookAssistance[ None, "ACPWindow", "ChatNotebookSettings" -> <| "ACPAgent" -> "Custom-000000000000" |> ],
    _Failure,
    { ShowNotebookAssistance::InvalidACPWindowSettings },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-ShowUnknownAgent"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Agent Menu*)

(* The toolbar's agent menu (UI.wl, acpAgentMenu) with two custom agents: a local one and one on devbox. The status of
   the agents is the tests' (acpAgentStatus is replaced): OpenCode and Antigravity are set up, Claude, Codex and the local
   custom agent are not. *)
VerificationTest[
    ClearAll[ menuItemInfo, menuTexts, withMenuStatus ];
    acpSetAgentConfigEntry[ $customID, <| "Name" -> "Zeta", "Command" -> { FileNameJoin @ { $agentsScratch, "no-such-zeta.exe" } } |> ];
    acpSetAgentConfigEntry[ $customID2, <| "Name" -> "Remote zeta", "Command" -> { "/srv/zeta" }, "Remote" -> $agentsSSH |> ];
    $menuStatus = <| "OpenCode" -> "Ready", "Antigravity" -> "Ready", $customID2 -> "Remote" |>;
    withMenuStatus // Attributes = { HoldFirst };
    withMenuStatus[ eval_ ] := Block[ { acpAgentStatus = <| "State" -> Lookup[ $menuStatus, #, "NotSetUp" ], "Path" -> None, "Detail" -> "Test" |> & }, eval ];
    (* strings of a view, without its icons and font options *)
    menuTexts[ expr_ ] := Select[
        Cases[ DeleteCases[ expr, _RawBoxes, Infinity ] /. HoldPattern[ PrivateFontOptions -> _ ] -> Nothing, _String, Infinity ],
        StringTrim[ # ] =!= "" && # =!= "\[Checkmark]" &
    ];
    (* an item of the menu: { its texts, whether its check mark is shown, its muted texts, the action it runs } *)
    menuItemInfo[ Delimiter ] := Delimiter;
    menuItemInfo[ RuleDelayed[ label_, code_ ] ] := {
        menuTexts @ label,
        FirstCase[ label, Style[ "\[Checkmark]", ShowContents -> c_ ] :> c, None, Infinity ],
        Cases[ label, Style[ s_String, ___, FontColor -> GrayLevel[ 0.5 ], ___ ] :> s, Infinity ],
        FirstCase[ Hold @ code, HoldPattern[ _[ "ACP", a_String, args___ ] ] :> { a, args }, None, Infinity ]
    };
    acpAgentIDs[ ],
    { "OpenCode", "Antigravity", "Claude", "Codex", $customID2, $customID },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Menu-Definitions"
]

(* Every agent with its icon and name, the window's agent checked, then "Configure agents...". An agent that is set up
   switches the window to it; one that is not is muted and opens the Agents window at it; the remote custom agent says
   where it runs and switches. In a remote window, the agents of this computer that are set up say "on this computer"
   (choosing one switches the window back to this computer); the window's own agent is offered whatever its status here
   (it runs on the window's host). *)
VerificationTest[
    withMenuStatus @ Module[ { items, local, remote },
        items  = Wolfram`Chatbook`ACP`UI`Private`agentMenuItems[ $agentsNB, # ] &;
        local  = items @ switchWindow[ ];
        remote = items @ switchWindow[ "Agent" -> "Codex", "Settings" -> <| "SSHSettings" -> $agentsSSH |> ];
        {
            menuItemInfo /@ local,
            menuItemInfo /@ remote,
            (* each agent's item has its icon, in a box of the same size *)
            Count[ local, RuleDelayed[ Row[ { _, " ", Pane[ _RawBoxes, { 16, 20. }, ___ ], " ", __ } ], _ ] ]
        }
    ],
    {
        {
            { { "OpenCode" }, True, { }, { "SwitchAgent", $agentsNB, "OpenCode" } },
            { { "Antigravity" }, False, { }, { "SwitchAgent", $agentsNB, "Antigravity" } },
            { { "Claude", "Not set up" }, False, { "Claude", "Not set up" }, { "ShowAgentsWindow", $agentsNB, "Claude" } },
            { { "Codex", "Not set up" }, False, { "Codex", "Not set up" }, { "ShowAgentsWindow", $agentsNB, "Codex" } },
            { { "Remote zeta", "on devbox" }, False, { "on devbox" }, { "SwitchAgent", $agentsNB, $customID2 } },
            { { "Zeta", "Not set up" }, False, { "Zeta", "Not set up" }, { "ShowAgentsWindow", $agentsNB, $customID } },
            Delimiter,
            { { "Configure agents\[Ellipsis]" }, False, { }, { "ShowAgentsWindow", $agentsNB, None } }
        },
        {
            { { "OpenCode", "on this computer" }, False, { "on this computer" }, { "SwitchAgent", $agentsNB, "OpenCode" } },
            { { "Antigravity", "on this computer" }, False, { "on this computer" }, { "SwitchAgent", $agentsNB, "Antigravity" } },
            { { "Claude", "Not set up" }, False, { "Claude", "Not set up" }, { "ShowAgentsWindow", $agentsNB, "Claude" } },
            { { "Codex" }, True, { }, { "SwitchAgent", $agentsNB, "Codex" } },
            { { "Remote zeta", "on devbox" }, False, { "on devbox" }, { "SwitchAgent", $agentsNB, $customID2 } },
            { { "Zeta", "Not set up" }, False, { "Zeta", "Not set up" }, { "ShowAgentsWindow", $agentsNB, $customID } },
            Delimiter,
            { { "Configure agents\[Ellipsis]" }, False, { }, { "ShowAgentsWindow", $agentsNB, None } }
        },
        6
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Menu-Items"
]

(* The menu's items and the gear run their actions (as a click does): a switch (acpSwitchAgent), or the Agents window
   at an agent or at none (acpShowAgentsWindow, AgentsWindow.wl's) *)
VerificationTest[
    withMenuStatus @ Block[
        {
            $menuLog = { },
            acpSwitchAgent      = (AppendTo[ $menuLog, { "Switch", ## } ]; Null) &,
            acpShowAgentsWindow = (AppendTo[ $menuLog, { "Show", ## } ]; Null) &
        },
        Module[ { items, gear },
            items = Wolfram`Chatbook`ACP`UI`Private`agentMenuItems[ $agentsNB, switchWindow[ ] ];
            gear  = Wolfram`Chatbook`ACP`UI`Private`acpAgentsButton @ $agentsNB;
            Scan[ #[[ 2 ]] &, items[[ { 1, 3, 5, -1 } ]] ];
            Cases[ gear, Button[ _, code_, ___ ] :> code, Infinity ];
            {
                $menuLog,
                Cases[ gear, HoldPattern[ BoxID -> id_ ] :> id, Infinity ],
                Cases[ gear, Tooltip[ _, t_String ] :> t, { 0, Infinity } ]
            }
        ]
    ],
    {
        {
            { "Switch", $agentsNB, "OpenCode" },
            { "Show", $agentsNB, "Claude" },
            { "Switch", $agentsNB, $customID2 },
            { "Show", $agentsNB, None },
            { "Show", $agentsNB, None }
        },
        { "ACPAgentsButton" },
        { "Configure agents" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Menu-Actions"
]

(* The menu is disabled while a turn runs or a session loads (as acpSwitchAgent refuses then), and its tooltip says why;
   otherwise the tooltip names the agent, with its version while it is connected. The label cuts a long name. *)
VerificationTest[
    withMenuStatus @ Module[ { info },
        info = Replace[
            Wolfram`Chatbook`ACP`UI`Private`acpAgentMenu[ $agentsNB, #, "OpenCode", Wolfram`Chatbook`ACP`UI`Private`folderLabelWidth[ False, None, "OpenCode" ] ],
            Tooltip[ ActionMenu[ _, _List, ___, HoldPattern[ BoxID -> "ACPAgentMenu" ], ___, HoldPattern[ Enabled -> e_ ], ___ ], t_ ] :> { e, menuTexts @ t }
        ] &;
        {
            info @ switchWindow[ "AgentInfo" -> <| "Name" -> "OpenCode", "Version" -> "2.5.0" |> ],
            info @ switchWindow[ "AgentInfo" -> <| "Name" -> "OpenCode", "Version" -> "2.5.0" |>, "Status" -> "Running", "CurrentTurn" -> "turn-1" ],
            info @ switchWindow[ "Restore" -> <| "Stage" -> "Loading" |> ],
            info @ switchWindow[ "Status" -> "Connecting" ],
            Wolfram`Chatbook`ACP`UI`Private`agentMenuName /@ { "Zeta", StringRepeat[ "x", 30 ], "a\:202eb" }
        }
    ],
    {
        { True, { "OpenCode 2.5.0 \[CenterDot] Switch agent" } },
        { False, { "OpenCode 2.5.0", "The agent can't be changed while it is working." } },
        { False, { "OpenCode", "The agent can't be changed while a session is loading." } },
        { True, { "OpenCode \[CenterDot] Switch agent" } },
        { "Zeta", StringRepeat[ "x", 23 ] <> "\[Ellipsis]", "a\:27e6U+202E\:27e7b" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Menu-Disabled"
]

(* The label's three looks (default, hover, pressed) share one icon, which is made once (a custom agent's icon is an
   image): the window's agent's icon is made for the label and for its item, every other agent's for its item *)
VerificationTest[
    withMenuStatus @ Block[ { $iconLog = { }, acpAgentIcon = (AppendTo[ $iconLog, # ]; RawBoxes[ "icon:" <> # ]) & },
        Wolfram`Chatbook`ACP`UI`Private`acpAgentMenu[
            $agentsNB,
            switchWindow[ "Agent" -> $customID ],
            "Zeta",
            Wolfram`Chatbook`ACP`UI`Private`folderLabelWidth[ False, None, "Zeta" ]
        ];
        { Count[ $iconLog, $customID ], Length @ $iconLog }
    ],
    { 2, 7 },
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Menu-LabelIcon"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    $acpAgentsFile = Automatic;
    resetConfig[ ];
    Quiet @ DeleteDirectory[ $agentsScratch, DeleteContents -> True ];
    DirectoryQ @ $agentsScratch,
    False,
    SameTest -> MatchQ,
    TestID   -> "ACPAgents-Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
