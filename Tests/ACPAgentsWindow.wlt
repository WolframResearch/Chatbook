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

(* Tests for the Agents window (AgentsWindow.wl, see docs/acp-window.md, "The Agents window"): the cards of each agent
   state as boxes, the setup panels per setup state (AgentSetup.wl's store faked, its actions stubbed), the form's
   validation and saving, removal, focus, Escape. No front end: acpShowAgentsWindow only updates the store. The
   configuration is the tests' own file, and programs are found in the tests' own folder. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-LoadACPContext"
]

VerificationTest[
    (* CI runs every test file in one kernel and one context: helpers that other test files define too are cleared
       first, so that none of their definitions is used here *)
    ClearAll[ awAction, awBoxes, awBoxIDs, awCalls, awContent, awEnv, awInfo, awLog, awMakeProgram, awPanel, awReset,
              awSetSetup, awStore, awTextQ, awWithEnv ];

    $awScratch = CreateDirectory[ ];
    $awBin     = FileNameJoin @ { $awScratch, "bin" };
    (* The configuration of the tests, not the developer's; restored by ACPAgentsWindow-Cleanup *)
    $awOldAgentsFile = $acpAgentsFile;
    $acpAgentsFile   = FileNameJoin @ { $awScratch, "Agents.wl" };
    $awOldLabels     = Wolfram`Chatbook`ACP`Transcript`Private`$acpNoFrontEndLabels;
    Wolfram`Chatbook`ACP`Transcript`Private`$acpNoFrontEndLabels = True;

    awMakeProgram[ path_String ] := (
        Quiet @ CreateDirectory[ DirectoryName @ path, CreateIntermediateDirectories -> True ];
        Export[ path, "", "Text" ];
        path
    );

    (* The program lookup of the tests: only their bin folder (a file named "opencode" is found on every system) *)
    awEnv[ ] := <|
        "PATH"            -> $awBin,
        "HomeDirectory"   -> None,
        "LocalAppData"    -> None,
        "OperatingSystem" -> $OperatingSystem
    |>;
    SetAttributes[ awWithEnv, HoldFirst ];
    awWithEnv[ eval_ ] := Block[ { Wolfram`Chatbook`ACP`Common`acpProgramEnvironment = awEnv }, acpRefreshAgentStatus[ ]; eval ];

    awReset[ ] := (
        Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None;
        acpRefreshAgentStatus[ ];
        Wolfram`Chatbook`ACP`AgentSetup`Private`$setups = <| |>;
        Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsStore = Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsDefaults;
        Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsSignature = None
    );
    awStore[ ] := Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsStore;
    awSetSetup[ id_String, record_Association ] := Wolfram`Chatbook`ACP`AgentSetup`Private`$setups[ id ] = record;
    awAction[ args___ ] := Wolfram`Chatbook`Common`acpAction[ "AgentsWindow", args ];

    awInfo[ id_ ] := Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsInfo @ id;
    awContent[ ] := Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsBoxes @ Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsContent[ ];
    awPanel[ id_, mode_ ] := Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsBoxes @
        Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsPanelView[ awInfo @ id, mode, awStore[ ] ];

    awBoxes[ expr_ ] := Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsBoxes @ expr;
    awTextQ[ expr_, text_String ] := AnyTrue[ Cases[ expr, s_String :> StringTrim[ s, "\"" ], Infinity ], StringContainsQ[ #, text ] & ];
    awBoxIDs[ expr_ ] := Cases[ expr, HoldPattern[ BoxID -> id_String ] :> id, Infinity ];

    (* Calls of stubbed functions *)
    $awLog = { };
    awLog[ name_ ] := Function[ AppendTo[ $awLog, { name, ## } ]; name ];
    awCalls[ name_ ] := Rest /@ Cases[ $awLog, { name, ___ } ];

    $awLocal   = "Custom-0123456789ab";
    $awRemote  = "Custom-ba9876543210";
    $awMissing = "Custom-aaaaaaaaaaaa";
    $awSSH     = Wolfram`Chatbook`Common`acpSSHSettings[ "u@devbox" ];
    $awSSHPort = Wolfram`Chatbook`Common`acpSSHSettings @ <| "MachineName" -> "devbox", "Username" -> "u", "Arguments" -> { "-p", "2222" } |>;
    $awProgram = awMakeProgram @ FileNameJoin @ { $awScratch, "custom", "zeta-acp.exe" };
    awMakeProgram @ FileNameJoin @ { $awBin, "opencode" };
    $awAdapter = awMakeProgram @ FileNameJoin @ { $awScratch, "Adapters", "Claude", "index.js" };
    $awNode    = awMakeProgram @ FileNameJoin @ { $awScratch, "Node", "node.exe" };
    $awCodex   = awMakeProgram @ FileNameJoin @ { $awScratch, "codex", "codex-acp.exe" };

    awReset[ ];
    { FileExistsQ @ $acpAgentsFile, AssociationQ @ $awSSH, AssociationQ @ $awSSHPort },
    { False, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Strings*)

(* The window's strings are non-empty, and every key it uses has an English default (and is used) *)
VerificationTest[
    Module[ { used, table },
        table = Wolfram`Chatbook`ACP`Common`$acpAgentsWindowStrings;
        used  = Union @ StringCases[
            ReadString @ FileNameJoin @ { DirectoryName[ $TestFileName, 2 ], "Source", "Chatbook", "ACP", "AgentsWindow.wl" },
            "acpLabel[" ~~ WhitespaceCharacter... ~~ "\"" ~~ key: Except[ "\"" ].. ~~ "\"" :> key
        ];
        {
            Select[ table, ! StringQ @ # || StringLength @ # === 0 & ],
            Select[ Keys @ table, ! StringStartsQ[ #, "AgentsWindow" ] & ],
            Complement[ used, Keys @ table ],
            Complement[ Keys @ table, used ]
        }
    ],
    { <| |>, { }, { }, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Strings"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Rows*)

(* Each kind of card: a built-in agent found on PATH (its path), one that is not set up (muted, "Set up..."), one set up
   by Chatbook ("Installed by Chatbook", the managed adapter), one with a command line of the user's own, a local custom
   agent (its path, Edit and Remove), a remote one ("Remote: u@devbox") and one whose program is gone *)
VerificationTest[
    awReset[ ];
    acpSetAgentConfigEntry[ "Claude", <| "Command" -> { $awNode, $awAdapter } |> ];
    acpSetAgentConfigEntry[ "Codex" , <| "Command" -> { $awCodex, "--verbose" } |> ];
    acpSetAgentConfigEntry[ $awLocal  , <| "Name" -> "Zeta", "Command" -> { $awProgram, "acp" } |> ];
    acpSetAgentConfigEntry[ $awRemote , <| "Name" -> "Remote zeta", "Remote" -> $awSSH, "Command" -> { "/opt/zeta/bin/zeta", "acp" } |> ];
    acpSetAgentConfigEntry[ $awMissing, <| "Name" -> "Gone", "Command" -> { FileNameJoin @ { $awScratch, "gone.exe" } } |> ];
    awWithEnv @ Block[ { Wolfram`Chatbook`ACP`Common`acpAdapterEntry = If[ # === "Claude", $awAdapter, None ] & },
        Module[ { status, content },
            status  = AssociationMap[ Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsStatusText @ awInfo @ # &, acpAgentIDs[ ] ];
            content = awContent[ ];
            {
                status[ "OpenCode" ][[ 1 ]] === Wolfram`Chatbook`ACP`Common`acpAbbreviatePath[ FileNameJoin @ { $awBin, "opencode" }, 54 ],
                status[ "Antigravity" ][[ 1 ]],
                status[ "Claude" ][[ 1 ]],
                status[ "Codex" ][[ 1 ;; 2 ]],
                status[ $awLocal ][[ 1 ]] === Wolfram`Chatbook`ACP`Common`acpAbbreviatePath[ $awProgram, 54 ],
                status[ $awRemote ][[ 1 ;; 2 ]],
                StringStartsQ[ status[ $awMissing ][[ 1 ]], "Program not found: " ],
                Sort @ Select[ awBoxIDs @ content, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ content, "Remote zeta" ] && awTextQ[ content, "Register new agent" ]
            }
        ]
    ],
    {
        True,
        "Not set up",
        "Installed by Chatbook",
        { "Custom command line", _String },
        True,
        { "Remote: u@devbox", "/opt/zeta/bin/zeta" },
        True,
        Sort @ {
            "ACPAgentsCard-OpenCode", "ACPAgentsEdit-OpenCode",
            "ACPAgentsCard-Antigravity", "ACPAgentsSetUp-Antigravity",
            "ACPAgentsCard-Claude", "ACPAgentsEdit-Claude",
            "ACPAgentsCard-Codex", "ACPAgentsEdit-Codex",
            "ACPAgentsCard-" <> $awMissing, "ACPAgentsEdit-" <> $awMissing, "ACPAgentsRemove-" <> $awMissing,
            "ACPAgentsCard-" <> $awRemote, "ACPAgentsEdit-" <> $awRemote, "ACPAgentsRemove-" <> $awRemote,
            "ACPAgentsCard-" <> $awLocal, "ACPAgentsEdit-" <> $awLocal, "ACPAgentsRemove-" <> $awLocal,
            "ACPAgentsRegister"
        },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-RowStates"
]

(* A running setup says so and keeps "Set up..." (which shows the progress); a name from the configuration file is
   neutralized (no linear syntax in boxes) *)
VerificationTest[
    awWithEnv @ Module[ { claude, content },
        Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None;
        acpRemoveAgentConfigEntry[ "Claude" ];
        acpSetAgentConfigEntry[ $awLocal, <| "Name" -> "Zeta \!\(\*StyleBox[\"x\"]\)", "Command" -> { $awProgram } |> ];
        awSetSetup[ "Claude", <| "State" -> "Installing", "Token" -> "t" |> ];
        claude  = awInfo[ "Claude" ];
        content = awContent[ ];
        {
            Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsStatusText[ claude ][[ 1 ]],
            MemberQ[ awBoxIDs @ content, "ACPAgentsSetUp-Claude" ],
            awTextQ[ content, "\!" ]
        }
    ],
    { "Setting up\[Ellipsis]", True, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-RowRunningAndNeutralized"
]

(* The signature of the list changes with the store and a setup's state, not with a setup's progress *)
VerificationTest[
    Module[ { sig = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsViewSignature, s0, s1, s2, s3 },
        awSetSetup[ "Claude", <| "State" -> "DownloadingNode", "Phase" -> "Archive", "Progress" -> 0.1, "Token" -> "t" |> ];
        s0 = sig[ ];
        awSetSetup[ "Claude", <| "State" -> "DownloadingNode", "Phase" -> "Archive", "Progress" -> 0.6, "Token" -> "t" |> ];
        s1 = sig[ ];
        awSetSetup[ "Claude", <| "State" -> "Installing", "Token" -> "t" |> ];
        s2 = sig[ ];
        awAction[ "Remove", $awLocal ];
        s3 = sig[ ];
        { s0 === s1, s1 === s2, s2 === s3 }
    ],
    { True, False, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Signature"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Setup Panels*)

(* Claude (an npm agent, not set up) by the state of its setup: the buttons and texts of each *)
VerificationTest[
    awWithEnv @ Module[ { panel },
        awReset[ ];
        panel[ record_ ] := (awSetSetup[ "Claude", record ]; awPanel[ "Claude", "Setup" ]);
        {
            With[ { p = panel @ <| "State" -> "Idle" |> }, {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "about 400 MB" ]
            } ],
            With[ { p = panel @ <| "State" -> "CheckingNode", "Token" -> "t" |> }, {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ awBoxes @ Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsProgressContent[ "Claude" ], "Looking for Node.js" ]
            } ],
            With[ { p = panel @ <| "State" -> "NeedsNode", "Token" -> "t" |> }, {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "Chatbook needs Node.js 22 or newer" ]
            } ],
            With[ { p = panel @ <| "State" -> "Failed", "Error" -> "Install", "ErrorParameters" -> <| |>, "Detail" -> "npm ERR! boom" |> }, {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "npm could not install the Claude adapter" ]
            } ],
            (* the finished setup saved its command line: the agent is ready *)
            acpSetAgentConfigEntry[ "Claude", <| "Command" -> { $awNode, $awAdapter } |> ];
            With[ { p = panel @ <| "State" -> "Done", "Command" -> { $awNode, $awAdapter } |> }, {
                acpRemoveAgentConfigEntry[ "Claude" ];
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "The Claude adapter is installed." ] && awTextQ[ p, "To sign in, run " ] && awTextQ[ p, "claude\" in a terminal" ]
            } ],
            With[ { p = panel @ <| "State" -> "Cancelled" |> }, {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "Setup was cancelled." ]
            } ]
        }
    ],
    {
        { { "ACPAgentsInstall-Claude", "ACPAgentsClosePanel-Claude", "ACPAgentsOwnCommand-Claude" }, True },
        { { "ACPAgentsCancelSetup-Claude" }, True },
        { { "ACPAgentsInstallNode-Claude", "ACPAgentsCancelSetup-Claude" }, True },
        { { "ACPAgentsInstall-Claude", "ACPAgentsCopyDetails-Claude", "ACPAgentsClosePanel-Claude" }, True },
        { { "ACPAgentsClosePanel-Claude" }, True },
        { { "ACPAgentsInstall-Claude", "ACPAgentsClosePanel-Claude", "ACPAgentsOwnCommand-Claude" }, True }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-NpmSetupPanel"
]

(* Node.js downloading: the percentage and a progress bar *)
VerificationTest[
    awSetSetup[ "Claude", <| "State" -> "DownloadingNode", "Phase" -> "Archive", "Progress" -> 0.5, "Token" -> "t" |> ];
    With[ { c = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsProgressContent[ "Claude" ] }, {
        awTextQ[ awBoxes @ c, "50%" ],
        MatchQ[ c, _[ { _, ProgressIndicator[ 0.5, ___ ] }, ___ ] ]
    } ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-DownloadProgress"
]

(* The panel's actions call AgentSetup.wl (stubbed); Copy details gives the failed step's output *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`ACP`Common`acpStartAgentSetup    = awLog[ "Start" ],
            Wolfram`Chatbook`ACP`Common`acpConfirmNodeInstall = awLog[ "Node" ],
            Wolfram`Chatbook`ACP`Common`acpCancelAgentSetup   = awLog[ "Cancel" ],
            $awLog = { }
        },
        awReset[ ];
        awAction[ "Install", "Claude" ];
        awAction[ "InstallNode", "Claude" ];
        awAction[ "CancelSetup", "Claude" ];
        awSetSetup[ "Claude", <| "State" -> "Failed", "Error" -> "Install", "Detail" -> "npm ERR! boom" |> ];
        {
            awCalls /@ { "Start", "Node", "Cancel" },
            awStore[ ][ "Panel" ],
            awAction[ "CopyDetails", "Claude" ]
        }
    ],
    {
        { { { "Claude" } }, { { "Claude" } }, { { "Claude" } } },
        <| "Agent" -> "Claude", "Mode" -> "Setup" |>,
        "npm ERR! boom"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-SetupActions"
]

(* Antigravity, not found: Get Antigravity (its download page), Locate..., Check again, and how to sign in *)
VerificationTest[
    awWithEnv @ Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsOpenURL = awLog[ "URL" ], $awLog = { } },
        awReset[ ];
        With[ { p = awPanel[ "Antigravity", "Setup" ] },
            {
                Select[ awBoxIDs @ p, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ p, "agy --login\" in a terminal" ],
                awTextQ[ p, "Get Antigravity" ],
                awAction[ "GetAgent", "Antigravity" ],
                awCalls[ "URL" ]
            }
        ]
    ],
    {
        { "ACPAgentsGetAgent-Antigravity", "ACPAgentsLocate-Antigravity", "ACPAgentsRefresh-Antigravity", "ACPAgentsClosePanel-Antigravity" },
        True,
        True,
        "https://antigravity.google/docs/cli",
        { { "https://antigravity.google/docs/cli" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-GetPanel"
]

(* A ready built-in agent's Edit panel: the command line it starts; Reset to default only for a command line of the
   user's own, and it removes it; Update only for the adapter that Chatbook installed (not for Codex's own command) *)
VerificationTest[
    awWithEnv @ Block[ { Wolfram`Chatbook`ACP`Common`acpAdapterEntry = If[ # === "Claude", $awAdapter, None ] & },
        Module[ { found, own, reset, codex, claude },
            awReset[ ];
            found = awPanel[ "OpenCode", "Edit" ];
            acpSetAgentConfigEntry[ "OpenCode", <| "Command" -> { $awProgram, "acp" }, "Environment" -> <| "OPENCODE_X" -> "secret" |> |> ];
            own   = awPanel[ "OpenCode", "Edit" ];
            reset = awAction[ "ResetCommand", "OpenCode" ];
            acpSetAgentConfigEntry[ "Codex" , <| "Command" -> { $awCodex } |> ];
            acpSetAgentConfigEntry[ "Claude", <| "Command" -> { $awNode, $awAdapter } |> ];
            acpRefreshAgentStatus[ ];
            codex  = awPanel[ "Codex", "Edit" ];
            claude = awPanel[ "Claude", "Edit" ];
            acpRemoveAgentConfigEntry /@ { "Codex", "Claude" };
            {
                awTextQ[ found, "opencode" ] && awTextQ[ found, " acp" ],
                MemberQ[ awBoxIDs @ found, "ACPAgentsResetCommand-OpenCode" ],
                MemberQ[ awBoxIDs @ own, "ACPAgentsResetCommand-OpenCode" ],
                awTextQ[ own, "OPENCODE_X" ] && ! awTextQ[ own, "secret" ],
                acpAgentConfigEntry[ "OpenCode" ],
                awStore[ ][ "Panel" ],
                MemberQ[ awBoxIDs @ codex, "ACPAgentsUpdate-Codex" ],
                MemberQ[ awBoxIDs @ claude, "ACPAgentsUpdate-Claude" ]
            }
        ]
    ],
    { True, False, True, True, None, <| "Agent" -> "OpenCode", "Mode" -> "Edit" |>, False, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-EditPanel"
]

(* A finished setup's record stays for the session: once the agent is no longer ready (here: its command line of the
   user's own reset to default, and no adapter on PATH), its setup panel offers Install again, not "is installed" *)
VerificationTest[
    awWithEnv @ Block[ { Wolfram`Chatbook`ACP`Common`acpAdapterEntry = If[ # === "Claude", $awAdapter, None ] & },
        Module[ { done, reset },
            awReset[ ];
            acpSetAgentConfigEntry[ "Claude", <| "Command" -> { $awNode, $awAdapter } |> ];
            awSetSetup[ "Claude", <| "State" -> "Done", "Command" -> { $awNode, $awAdapter } |> ];
            done = awPanel[ "Claude", "Setup" ];
            acpSetAgentConfigEntry[ "Claude", <| "Command" -> { $awCodex } |> ];
            awAction[ "ResetCommand", "Claude" ];
            reset = awPanel[ "Claude", "Setup" ];
            {
                Select[ awBoxIDs @ done, StringStartsQ[ "ACPAgents" ] ],
                acpAgentStatus[ "Claude" ][ "State" ],
                awStore[ ][ "Panel" ],
                Select[ awBoxIDs @ reset, StringStartsQ[ "ACPAgents" ] ],
                awTextQ[ reset, "is installed" ]
            }
        ]
    ],
    {
        { "ACPAgentsClosePanel-Claude" },
        "NotSetUp",
        <| "Agent" -> "Claude", "Mode" -> "Setup" |>,
        { "ACPAgentsInstall-Claude", "ACPAgentsClosePanel-Claude", "ACPAgentsOwnCommand-Claude" },
        False
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-DoneNotReady"
]

(* A built-in agent whose configured program is gone: "Check again" can't help (the configured command line is used), so
   its setup panel offers Reset to default, which brings back the program found (OpenCode on the tests' PATH); an npm
   agent's too, next to Install. Without a command line of the user's own there is none (ACPAgentsWindow-GetPanel). *)
VerificationTest[
    awWithEnv @ Module[ { gone, opencode, codex },
        awReset[ ];
        gone = FileNameJoin @ { $awScratch, "old", "opencode.exe" };
        acpSetAgentConfigEntry[ "OpenCode", <| "Command" -> { gone, "acp" } |> ];
        acpSetAgentConfigEntry[ "Codex", <| "Command" -> { FileNameJoin @ { $awScratch, "old", "codex-acp.exe" } } |> ];
        opencode = awPanel[ "OpenCode", "Setup" ];
        codex    = awPanel[ "Codex", "Setup" ];
        {
            acpAgentStatus[ "OpenCode" ][ "State" ],
            Select[ awBoxIDs @ opencode, StringStartsQ[ "ACPAgents" ] ],
            Select[ awBoxIDs @ codex, StringStartsQ[ "ACPAgents" ] ],
            awAction[ "ResetCommand", "OpenCode" ];
            { acpAgentConfigEntry[ "OpenCode" ], acpAgentStatus[ "OpenCode" ][ "Detail" ], awStore[ ][ "Panel" ] }
        }
    ],
    {
        "NotSetUp",
        { "ACPAgentsGetAgent-OpenCode", "ACPAgentsLocate-OpenCode", "ACPAgentsResetCommand-OpenCode", "ACPAgentsRefresh-OpenCode", "ACPAgentsClosePanel-OpenCode" },
        { "ACPAgentsInstall-Codex", "ACPAgentsResetCommand-Codex", "ACPAgentsClosePanel-Codex", "ACPAgentsOwnCommand-Codex" },
        { None, "Detected", <| "Agent" -> "OpenCode", "Mode" -> "Edit" |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-ResetMissingCommand"
]

(* A custom agent whose program is gone (the agent menu opens the window at it): its setup panel says it was not found
   (Locate..., Check again; no Reset to default). Once the program is back, the panel is its form (with its icon), which
   saves the agent under its ID; never a built-in agent's Edit panel. Reset to default never deletes a custom agent. *)
VerificationTest[
    awWithEnv @ Module[ { program, icon, missing, found, edit, saved },
        awReset[ ];
        program = awMakeProgram @ FileNameJoin @ { $awScratch, "custom2", "eta-acp.exe" };
        icon    = <| "PNG" -> "iVBORw0KGgo=" |>;
        acpSetAgentConfigEntry[ $awLocal, <| "Name" -> "Eta", "Icon" -> icon, "Command" -> { program }, "Environment" -> <| "ETA_KEY" -> "k" |> |> ];
        DeleteFile @ program;
        acpShowAgentsWindow[ None, $awLocal ];
        missing = awPanel[ $awLocal, "Setup" ];
        awMakeProgram @ program;
        awAction[ "Refresh" ];
        found = awPanel[ $awLocal, "Setup" ];
        edit  = awPanel[ $awLocal, "Edit" ];
        {
            KeyTake[ awStore[ ], { "Panel", "Focus", "FormIcon" } ],
            Select[ awBoxIDs @ missing, StringStartsQ[ "ACPAgents" ] ],
            Complement[ { "ACPAgentsFormName", "ACPAgentsFormProgram", "ACPAgentsFormSave" }, awBoxIDs @ found ],
            Select[ Join[ awBoxIDs @ found, awBoxIDs @ edit ], StringStartsQ[ "ACPAgentsResetCommand" | "ACPAgentsOwnCommand" ] ],
            awAction[ "ResetCommand", $awLocal ],
            acpAgentConfigEntry[ $awLocal ][ "Name" ],
            saved = Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields = <| "Name" -> "Eta 2", "Program" -> program |> & },
                awAction[ "Save", None ]
            ];
            { saved, acpAgentConfigEntry @ $awLocal, awStore[ ][ "Panel" ] }
        }
    ],
    {
        <| "Panel" -> <| "Agent" -> $awLocal, "Mode" -> "Setup" |>, "Focus" -> $awLocal, "FormIcon" -> <| "PNG" -> "iVBORw0KGgo=" |> |>,
        { "ACPAgentsLocate-" <> $awLocal, "ACPAgentsRefresh-" <> $awLocal, "ACPAgentsClosePanel-" <> $awLocal },
        { },
        { },
        Missing[ "NotBuiltIn", $awLocal ],
        "Eta",
        { $awLocal, <| "Name" -> "Eta 2", "Icon" -> <| "PNG" -> "iVBORw0KGgo=" |>, "Command" -> { _String } |>, None }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-CustomSetupPanel"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Form*)

(* The fields a form starts with: empty for a new agent, a custom agent's registration, a built-in agent's command line
   in use and only the user's own environment *)
VerificationTest[
    awWithEnv @ Module[ { initial = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsInitialFields },
        awReset[ ];
        acpSetAgentConfigEntry[ $awRemote, <|
            "Name"        -> "Remote zeta",
            "Remote"      -> $awSSHPort,
            "Command"     -> { "/opt/zeta/bin/zeta", "acp", "a b" },
            "Environment" -> <| "A" -> "1", "B" -> "x=y" |>
        |> ];
        { initial[ "New" ], initial[ $awRemote ], initial[ "OpenCode" ] }
    ],
    {
        <| "Name" -> "", "Location" -> "Local", "Host" -> "", "Program" -> "", "Arguments" -> "", "Environment" -> "" |>,
        <|
            "Name" -> "Remote zeta", "Location" -> "Remote", "Host" -> "u@devbox", "Program" -> "/opt/zeta/bin/zeta",
            "Arguments" -> "acp \"a b\"", "Environment" -> "A=1\nB=x=y"
        |>,
        <| "Name" -> "OpenCode", "Location" -> "Local", "Host" -> "", "Program" -> _String? (StringEndsQ[ "opencode" ]), "Arguments" -> "acp", "Environment" -> "" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-InitialFields"
]

(* Validation: each field's error, in the form's words *)
VerificationTest[
    Module[ { entry = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormEntry, errors },
        errors[ target_, fields_ ] := Replace[ entry[ target, fields, None ], { f_Failure :> f[ "Errors" ], other_ :> other } ];
        {
            errors[ "New", <| |> ],
            errors[ "New", <| "Name" -> StringRepeat[ "x", 81 ], "Program" -> $awProgram |> ],
            errors[ "New", <| "Name" -> "a\nb", "Program" -> $awProgram |> ],
            errors[ "New", <| "Name" -> "Zeta", "Program" -> $awProgram, "Arguments" -> "--x \"open" |> ],
            errors[ "New", <| "Name" -> "Zeta", "Program" -> $awProgram, "Environment" -> "A=1\n1B=2" |> ],
            errors[ "New", <| "Name" -> "Zeta", "Program" -> FileNameJoin @ { $awScratch, "nothing.exe" } |> ],
            errors[ "New", <| "Name" -> "Zeta", "Location" -> "Remote", "Program" -> "zeta" |> ],
            errors[ "New", <| "Name" -> "Zeta", "Location" -> "Remote", "Host" -> "bad host!", "Program" -> "-zeta" |> ]
        }
    ],
    {
        <| "Name" -> "Enter a name.", "Program" -> "Enter the agent's program." |>,
        <| "Name" -> "The name can have at most 80 characters." |>,
        <| "Name" -> "The name must be one line of text." |>,
        <| "Arguments" -> "A double quote is not closed." |>,
        <| "Environment" -> _String? (StringStartsQ[ "Line 2 is not NAME=value" ]) |>,
        <| "Program" -> _String? (StringStartsQ[ "No program \"" ]) |>,
        <| "Host" -> "Enter the computer as user@host." |>,
        <| "Host" -> _String? (StringStartsQ[ "This is not a host" ]), "Program" -> _String? (StringStartsQ[ "Enter a path" ]) |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormValidation"
]

(* Environment values that ACPLink can't pass to a program on Windows (a value with "=", or with a space at either end):
   the field's error names them, on Windows only. In the form: local agents (custom or built-in) on this computer's
   system, never a remote agent (its launch script exports the values). *)
VerificationTest[
    Module[ { error = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsEnvironmentError, entry, windowsQ, env },
        entry    = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormEntry;
        windowsQ = $OperatingSystem === "Windows";
        env      = <| "A" -> "x=y", "B" -> " v", "C" -> "w ", "D" -> "ok", "E" -> "" |>;
        {
            error[ env, "Windows" ],
            error[ KeyTake[ env, { "D", "E" } ], "Windows" ],
            error[ env, "Unix" ],
            error[ env, "MacOSX" ],
            Replace[
                entry[ "New", <| "Name" -> "Zeta", "Program" -> $awProgram, "Environment" -> "NODE_OPTIONS=--max-old-space-size=4096\nOK=1" |>, None ],
                { f_Failure :> f[ "Errors" ], e_Association :> e[ "Environment" ] }
            ] === If[ windowsQ,
                <| "Environment" -> "Windows can't pass NODE_OPTIONS to the program: a value can't contain \"=\" or start or end with a space." |>,
                <| "NODE_OPTIONS" -> "--max-old-space-size=4096", "OK" -> "1" |>
            ],
            FailureQ @ entry[ "Codex", <| "Program" -> $awCodex, "Environment" -> "K=v " |>, None ] === windowsQ,
            entry[ "New", <| "Name" -> "Zeta", "Location" -> "Remote", "Host" -> "u@devbox", "Program" -> "zeta", "Environment" -> "A=x=y" |>, None ][ "Environment" ]
        }
    ],
    {
        "Windows can't pass A, B, C to the program: a value can't contain \"=\" or start or end with a space.",
        None,
        None,
        None,
        True,
        True,
        <| "A" -> "x=y" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormEnvironmentWindows"
]

(* Valid entries: a local and a remote custom agent (with the form's icon), and a built-in agent's own command line
   (only Command and Environment), each one that the configuration accepts *)
VerificationTest[
    Module[ { entry = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormEntry, local, remote, builtin, icon },
        icon    = <| "PNG" -> "iVBORw0KGgo=" |>;
        (* the line breaks that the front end's input field types: Return and Shift+Return *)
        local   = entry[ "New", <| "Name" -> " Zeta ", "Program" -> $awProgram, "Arguments" -> "acp \"a b\"", "Environment" -> "A=1\[IndentingNewLine]\nB=2\[LineSeparator]C=3" |>, icon ];
        remote  = entry[ "New", <| "Name" -> "Remote zeta", "Location" -> "Remote", "Host" -> "u@devbox", "Program" -> "~/bin/zeta" |>, None ];
        builtin = entry[ "Codex", <| "Name" -> "ignored", "Location" -> "Remote", "Program" -> $awCodex, "Arguments" -> "--verbose" |>, icon ];
        {
            local,
            remote,
            builtin,
            acpValidAgentEntryQ[ "Custom-000000000001", local ],
            acpValidAgentEntryQ[ "Custom-000000000001", remote ],
            acpValidAgentEntryQ[ "Codex", builtin ]
        }
    ],
    {
        <| "Name" -> "Zeta", "Icon" -> <| "PNG" -> "iVBORw0KGgo=" |>, "Command" -> { $awProgram, "acp", "a b" }, "Environment" -> <| "A" -> "1", "B" -> "2", "C" -> "3" |> |>,
        <| "Name" -> "Remote zeta", "Remote" -> $awSSH, "Command" -> { "~/bin/zeta" } |>,
        <| "Command" -> { $awCodex, "--verbose" } |>,
        True,
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormEntries"
]

(* The host field keeps a remote agent's SSH options while it names the same host *)
VerificationTest[
    Module[ { ssh = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormSSH },
        acpSetAgentConfigEntry[ $awRemote, <| "Name" -> "Remote zeta", "Remote" -> $awSSHPort, "Command" -> { "zeta" } |> ];
        { ssh[ $awRemote, "u@devbox" ], ssh[ $awRemote, "v@devbox" ], ssh[ "New", "u@devbox" ], ssh[ "New", "" ] }
    ],
    { $awSSHPort, Wolfram`Chatbook`Common`acpSSHSettings[ "v@devbox" ], $awSSH, None },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormSSH"
]

(* A built-in agent's vendor program ("VendorCLI": Claude's claude, Codex's codex), which doesn't speak ACP, is refused
   by its file name (a path, a Windows extension, any case) in every form, local (before "not found") or remote, naming
   its adapter; the adapters are programs. Data-driven: an agent added to $acpAgents is refused the same way. *)
VerificationTest[
    awWithEnv @ Module[ { entry = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormEntry, program, remote },
        program[ target_, fields_ ] := Replace[
            entry[ target, fields, None ],
            { f_Failure :> f[ "Errors" ][ "Program" ], e_Association :> e[ "Command" ] }
        ];
        remote = <| "Name" -> "Zeta", "Location" -> "Remote", "Host" -> "u@devbox" |>;
        {
            program[ "New", <| "Name" -> "Zeta", "Program" -> "claude" |> ],
            program[ "New", <| remote, "Program" -> "~/.local/bin/claude" |> ],
            program[ $awLocal, <| "Name" -> "Zeta", "Program" -> "C:\\tools\\Claude.CMD" |> ],
            program[ "Claude", <| "Program" -> "codex" |> ],
            program[ "Codex", <| "Program" -> "/usr/local/bin/codex.ps1" |> ],
            program[ "New", <| remote, "Program" -> "~/.local/bin/claude-agent-acp" |> ],
            program[ "Codex", <| "Program" -> $awCodex |> ] === { $awCodex },
            Block[
                {
                    Wolfram`Chatbook`ACP`Common`$acpAgents = Append[
                        Wolfram`Chatbook`ACP`Common`$acpAgents,
                        "Zed" -> <| "Name" -> "Zed", "VendorCLI" -> "zed", "Setup" -> <| "Bin" -> "zed-acp" |> |>
                    ]
                },
                program[ "New", <| remote, "Program" -> "/opt/zed/bin/zed" |> ]
            ]
        }
    ],
    {
        "claude is Claude's own program, which doesn't speak ACP. Use its ACP adapter, claude-agent-acp.",
        "claude is Claude's own program, which doesn't speak ACP. Use its ACP adapter, claude-agent-acp.",
        "Claude.CMD is Claude's own program, which doesn't speak ACP. Use its ACP adapter, claude-agent-acp.",
        "codex is Codex's own program, which doesn't speak ACP. Use its ACP adapter, codex-acp.",
        "codex.ps1 is Codex's own program, which doesn't speak ACP. Use its ACP adapter, codex-acp.",
        { "~/.local/bin/claude-agent-acp" },
        True,
        "zed is Zed's own program, which doesn't speak ACP. Use its ACP adapter, zed-acp."
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormVendorProgram"
]

(* Arguments typed into the Program field (a space before any path separator) are refused, remote or local (before "not
   found"); a path with spaces is a program *)
VerificationTest[
    awWithEnv @ Module[ { entry = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormEntry, program, remote, spaced },
        program[ target_, fields_ ] := Replace[
            entry[ target, fields, None ],
            { f_Failure :> f[ "Errors" ][ "Program" ], e_Association :> e[ "Command" ] }
        ];
        remote = <| "Name" -> "Zeta", "Location" -> "Remote", "Host" -> "u@devbox" |>;
        spaced = awMakeProgram @ FileNameJoin @ { $awScratch, "my agents", "zeta-acp.exe" };
        {
            program[ "New", <| remote, "Program" -> "npx -y @agentclientprotocol/codex-acp" |> ],
            program[ "New", <| "Name" -> "Zeta", "Program" -> "npx -y @agentclientprotocol/codex-acp" |> ],
            program[ "Codex", <| "Program" -> "codex-acp --verbose" |> ],
            program[ "New", <| "Name" -> "Zeta", "Program" -> spaced |> ] === { spaced },
            program[ "New", <| remote, "Program" -> "~/my agents/zeta" |> ]
        }
    ],
    {
        "Enter only the program here, and its arguments in the Arguments field.",
        "Enter only the program here, and its arguments in the Arguments field.",
        "Enter only the program here, and its arguments in the Arguments field.",
        True,
        { "~/my agents/zeta" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormProgramArguments"
]

(* Shown from a remote ACP window (faked: its SSH settings have ssh arguments that the Host field doesn't show), a new
   agent's form starts on its host, and while the Host field names it the saved agent gets the window's whole settings.
   Shown from a local window, from one with invalid stored settings, or from none, the form starts local again. *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`ACP`Common`acpWindowSSH = Replace[
                #,
                {
                    NotebookObject[ "aw-remote" ]  -> $awSSHPort,
                    NotebookObject[ "aw-invalid" ] -> Failure[ "InvalidSSHSettings", <| |> ],
                    _                              -> None
                }
            ] &
        },
        Module[
            {
                initial = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsInitialFields,
                ssh     = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormSSH,
                fields, remote, id, saved, local
            },
            awReset[ ];
            acpShowAgentsWindow[ NotebookObject[ "aw-remote" ], None ];
            awAction[ "Register" ];
            fields = initial[ "New" ];
            remote = { awStore[ ][ "OwnerSSH" ], fields, ssh[ "New", "u@devbox" ], ssh[ "New", "v@devbox" ] };
            id = Block[
                {
                    Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields =
                        <| fields, "Name" -> "Remote eta", "Program" -> "~/bin/eta" |> &
                },
                awAction[ "Save", None ]
            ];
            saved = acpAgentConfigEntry[ id ][ "Remote" ];
            acpRemoveAgentConfigEntry @ id;
            local = Table[
                acpShowAgentsWindow[ owner, None ];
                { awStore[ ][ "OwnerSSH" ], KeyTake[ initial[ "New" ], { "Location", "Host" } ], ssh[ "New", "u@devbox" ] },
                { owner, { NotebookObject[ "aw-local" ], NotebookObject[ "aw-invalid" ], None } }
            ];
            { remote, saved, local }
        ]
    ],
    {
        {
            $awSSHPort,
            <| "Name" -> "", "Location" -> "Remote", "Host" -> "u@devbox", "Program" -> "", "Arguments" -> "", "Environment" -> "" |>,
            $awSSHPort,
            Wolfram`Chatbook`Common`acpSSHSettings[ "v@devbox" ]
        },
        $awSSHPort,
        ConstantArray[ { None, <| "Location" -> "Local", "Host" -> "" |>, $awSSH }, 3 ]
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-OwnerPrefill"
]

(* After a successful Save, the saved agent's card is scrolled into view (agentsScheduleFocus stubbed, the window faked);
   a form with errors scrolls nowhere *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsWindowOf      = NotebookObject[ "aw-test" ] &,
            Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsScheduleFocus = awLog[ "Focus" ],
            $awLog = { }
        },
        Module[ { save = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsSave, bad, id, calls },
            awReset[ ];
            bad   = save[ "New", <| "Name" -> "" |> ];
            id    = save[ "New", <| "Name" -> "Psi", "Program" -> $awProgram |> ];
            calls = awCalls[ "Focus" ];
            acpRemoveAgentConfigEntry @ id;
            { FailureQ @ bad, calls === { { NotebookObject[ "aw-test" ], id } } }
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-SaveScrollsToCard"
]

(* Register new agent..., Save (the fields are the window's TaggingRules: stubbed): a new custom agent in the tests'
   configuration file, focused; an invalid form keeps the configuration and shows its errors *)
VerificationTest[
    Module[ { fields, bad, id, ids },
        awReset[ ];
        awAction[ "Register" ];
        fields = <| "Name" -> "Omega", "Location" -> "Local", "Program" -> $awProgram, "Arguments" -> "acp" |>;
        bad    = Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields = <| "Name" -> "" |> & },
            { awAction[ "Save", None ], awStore[ ][ "Errors" ], awStore[ ][ "Panel" ] }
        ];
        ids = acpAgentIDs[ ];
        id  = Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields = fields & }, awAction[ "Save", None ] ];
        {
            bad,
            StringMatchQ[ id, "Custom-" ~~ Repeated[ HexadecimalCharacter, { 12 } ] ] && ! MemberQ[ ids, id ],
            acpAgentConfigEntry @ id,
            KeyTake[ awStore[ ], { "Panel", "Focus", "Errors" } ] === <| "Panel" -> None, "Focus" -> id, "Errors" -> <| |> |>,
            StringContainsQ[ ReadString @ $acpAgentsFile, "Omega" ]
        }
    ],
    {
        {
            _Failure,
            <| "Name" -> "Enter a name.", "Program" -> "Enter the agent's program." |>,
            <| "Agent" -> "New", "Mode" -> "Form" |>
        },
        True,
        <| "Name" -> "Omega", "Command" -> { $awProgram, "acp" } |>,
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-SaveNew"
]

(* Editing: a custom agent keeps its ID (and its icon unless removed); a built-in agent gets its own command line *)
VerificationTest[
    awWithEnv @ Module[ { save = Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsSave, icon = <| "PNG" -> "iVBORw0KGgo=" |> },
        awReset[ ];
        acpSetAgentConfigEntry[ $awLocal, <| "Name" -> "Zeta", "Icon" -> icon, "Command" -> { $awProgram } |> ];
        awAction[ "Edit", $awLocal ];
        {
            awStore[ ][ "Panel" ],
            awStore[ ][ "FormIcon" ],
            save[ $awLocal, <| "Name" -> "Zeta 2", "Program" -> $awProgram |> ],
            acpAgentConfigEntry @ $awLocal,
            awAction[ "OwnCommand", "Codex" ],
            save[ "Codex", <| "Program" -> $awCodex, "Environment" -> "K=v" |> ],
            acpAgentConfigEntry[ "Codex" ],
            acpAgentStatus[ "Codex" ][ "Detail" ]
        }
    ],
    {
        <| "Agent" -> $awLocal, "Mode" -> "Form" |>,
        <| "PNG" -> "iVBORw0KGgo=" |>,
        $awLocal,
        <| "Name" -> "Zeta 2", "Icon" -> <| "PNG" -> "iVBORw0KGgo=" |>, "Command" -> { $awProgram } |>,
        "Codex",
        "Codex",
        <| "Command" -> { $awCodex }, "Environment" -> <| "K" -> "v" |> |>,
        "Configured"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-SaveEdit"
]

(* A configuration file that can't be written: the form says so *)
VerificationTest[
    Block[ { Wolfram`Chatbook`ACP`Common`acpSetAgentConfigEntry = Failure[ "AgentsFileNotWritten", <| "File" -> "X:/Agents.wl" |> ] & },
        awReset[ ];
        awAction[ "Register" ];
        {
            Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsSave[ "New", <| "Name" -> "Zeta", "Program" -> $awProgram |> ],
            awStore[ ][ "Errors" ],
            awStore[ ][ "Panel" ]
        }
    ],
    {
        Failure[ "AgentsFileNotWritten", _ ],
        <| "Save" -> "The agents file could not be written: X:/Agents.wl" |>,
        <| "Agent" -> "New", "Mode" -> "Form" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-SaveNotWritten"
]

(* The form's icon: an image file becomes the icon, another file is an error; Remove clears it *)
VerificationTest[
    Module[ { png, txt },
        awReset[ ];
        awAction[ "Register" ];
        png = FileNameJoin @ { $awScratch, "icon.png" };
        Export[ png, Image[ ConstantArray[ { 1, 0, 0 }, { 8, 8 } ] ], "PNG" ];
        txt = Export[ FileNameJoin @ { $awScratch, "icon.txt" }, "not an image", "Text" ];
        {
            awAction[ "ChooseIcon", txt ],
            awStore[ ][ "Errors" ],
            KeyExistsQ[ awAction[ "ChooseIcon", png ], "PNG" ],
            { awStore[ ][ "Errors" ], AssociationQ @ awStore[ ][ "FormIcon" ] },
            MatchQ[ Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsIconPreview @ awStore[ ][ "FormIcon" ], _Image ],
            awAction[ "RemoveIcon" ];
            awStore[ ][ "FormIcon" ]
        }
    ],
    { Failure[ "NotAnImage", _ ], <| "Icon" -> "This file is not an image." |>, True, { <| |>, True }, True, None },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormIcon"
]

(* A remote agent's Browse...: the file picker (stubbed) on the form's host, starting at the program's path, with the
   window's continuation; an invalid host is the host field's error instead *)
VerificationTest[
    Block[ { Wolfram`Chatbook`ACP`Common`acpFolderPickerOpenFile = awLog[ "Picker" ], $awLog = { } },
        awReset[ ];
        awAction[ "Register" ];
        Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields = <| "Host" -> "bad host!", "Program" -> "" |> & },
            awAction[ "BrowseRemote", NotebookObject[ "aw-test" ] ]
        ];
        {
            awStore[ ][ "Errors" ],
            Block[ { Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsFormFields = <| "Host" -> "u@devbox", "Program" -> "/opt/zeta/bin/zeta" |> & },
                awAction[ "BrowseRemote", NotebookObject[ "aw-test" ] ]
            ],
            awCalls[ "Picker" ],
            awStore[ ][ "Errors" ]
        }
    ],
    {
        <| "Host" -> _String? (StringStartsQ[ "This is not a host" ]) |>,
        "Picker",
        { { NotebookObject[ "aw-test" ], $awSSH, "/opt/zeta/bin/zeta", Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsSetProgram } },
        <| |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-BrowseRemote"
]

(* The form as boxes: a custom agent's fields (name, icon, location, host), a built-in agent's (program, arguments,
   environment), and the errors under their fields. The Location labels are setters of their options too (front end
   only: RadioButtonBar's Method -> "Active"). *)
VerificationTest[
    awWithEnv @ Module[ { custom, builtin },
        awReset[ ];
        awAction[ "Register" ];
        Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsUpdate @ <| "Errors" -> <| "Program" -> "Enter the agent's program." |> |>;
        custom = awContent[ ];
        awAction[ "OwnCommand", "Codex" ];
        builtin = awPanel[ "Codex", "Form" ];
        {
            Complement[
                { "ACPAgentsFormName", "ACPAgentsFormHost", "ACPAgentsFormProgram", "ACPAgentsFormArguments", "ACPAgentsFormEnvironment",
                  "ACPAgentsFormBrowseRemote", "ACPAgentsFormSave", "ACPAgentsFormCancel", "ACPAgentsCard-New" },
                awBoxIDs @ custom
            ],
            awTextQ[ custom, "Enter the agent's program." ] && awTextQ[ custom, "Another computer (SSH)" ],
            Union @ Cases[
                custom,
                SetterBox[ Dynamic[ CurrentValue[ _, { TaggingRules, "ACPAgents", "Form", "Location" } ] ], { value_String }, ___ ] :> value,
                Infinity
            ],
            Intersection[ awBoxIDs @ builtin, { "ACPAgentsFormName", "ACPAgentsFormHost", "ACPAgentsFormBrowseRemote" } ],
            awTextQ[ builtin, "instead of the one it finds" ],
            MemberQ[ awBoxIDs @ builtin, "ACPAgentsFormProgram" ]
        }
    ],
    { { }, True, { "Local", "Remote" }, { }, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FormView"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Remove*)

(* Remove asks first (in the card); Cancel and Escape keep the agent; the confirmation removes it from the file *)
VerificationTest[
    Module[ { asked, card },
        awReset[ ];
        acpSetAgentConfigEntry[ $awLocal, <| "Name" -> "Zeta", "Command" -> { $awProgram } |> ];
        awAction[ "Remove", $awLocal ];
        asked = awStore[ ][ "ConfirmRemove" ];
        card  = awContent[ ];
        awAction[ "CancelRemove" ];
        awAction[ "Remove", $awLocal ];
        {
            asked,
            Select[ awBoxIDs @ card, StringStartsQ[ #, "ACPAgentsRemove" ] && StringEndsQ[ #, $awLocal ] & ],
            awTextQ[ card, "Remove Zeta?" ],
            awAction[ "Escape" ],
            awStore[ ][ "ConfirmRemove" ],
            MemberQ[ acpAgentIDs[ ], $awLocal ],
            awAction[ "ConfirmRemove", $awLocal ];
            { MemberQ[ acpAgentIDs[ ], $awLocal ], acpAgentConfigEntry @ $awLocal, awStore[ ][ "ConfirmRemove" ], awStore[ ][ "Focus" ] }
        }
    ],
    {
        $awLocal,
        { "ACPAgentsRemoveConfirm-" <> $awLocal, "ACPAgentsRemoveCancel-" <> $awLocal },
        True,
        "CancelledRemove",
        None,
        True,
        { False, None, None, None }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Remove"
]

(* A removal that can't be written is a notice above the list; a built-in agent is never removed *)
VerificationTest[
    Module[ { notice },
        awReset[ ];
        acpSetAgentConfigEntry[ $awLocal, <| "Name" -> "Zeta", "Command" -> { $awProgram } |> ];
        Block[ { Wolfram`Chatbook`ACP`Common`acpRemoveAgentConfigEntry = Failure[ "AgentsFileNotWritten", <| "File" -> "X:/Agents.wl" |> ] & },
            awAction[ "ConfirmRemove", $awLocal ]
        ];
        notice = awStore[ ][ "Notice" ];
        {
            notice,
            awTextQ[ awContent[ ], "could not be written" ],
            awAction[ "ConfirmRemove", "OpenCode" ],
            awAction[ "Refresh" ];
            awStore[ ][ "Notice" ]
        }
    ],
    { "The agents file could not be written: X:/Agents.wl", True, Missing[ "NotCustom", "OpenCode" ], None },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-RemoveNotWritten"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Focus and Escape*)

(* acpShowAgentsWindow's focus (no front end: no window, the store is updated): an agent that is not set up opens its
   setup panel, a ready one is only highlighted (the open panel stays), an unknown one changes nothing *)
VerificationTest[
    awWithEnv @ Module[ { states = { } },
        awReset[ ];
        AppendTo[ states, { acpShowAgentsWindow[ None, "Antigravity" ], KeyTake[ awStore[ ], { "Focus", "Panel" } ] } ];
        AppendTo[ states, { acpShowAgentsWindow[ None, "OpenCode" ], KeyTake[ awStore[ ], { "Focus", "Panel" } ] } ];
        AppendTo[ states, { acpShowAgentsWindow[ None, "Custom-ffffffffffff" ], KeyTake[ awStore[ ], { "Focus", "Panel" } ] } ];
        AppendTo[ states, { acpShowAgentsWindow[ None, None ], KeyTake[ awStore[ ], { "Focus", "Panel" } ] } ];
        states
    ],
    {
        { None, <| "Focus" -> "Antigravity", "Panel" -> <| "Agent" -> "Antigravity", "Mode" -> "Setup" |> |> },
        { None, <| "Focus" -> "OpenCode", "Panel" -> <| "Agent" -> "Antigravity", "Mode" -> "Setup" |> |> },
        { None, <| "Focus" -> "OpenCode", "Panel" -> <| "Agent" -> "Antigravity", "Mode" -> "Setup" |> |> },
        { None, <| "Focus" -> "OpenCode", "Panel" -> <| "Agent" -> "Antigravity", "Mode" -> "Setup" |> |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Focus"
]

(* The focused card, and the card with an open panel, have the accent color's frame; the others don't *)
VerificationTest[
    awWithEnv @ Module[ { frame },
        frame[ id_ ] := FirstCase[
            Wolfram`Chatbook`ACP`AgentsWindow`Private`agentsCard[ id, awStore[ ] ],
            HoldPattern[ FrameStyle -> Directive[ _, c_ ] ] :> c,
            None,
            Infinity
        ];
        { frame[ "OpenCode" ], frame[ "Antigravity" ], frame[ "Codex" ] } === {
            Wolfram`Chatbook`ACP`Common`$sessionsAccent,
            Wolfram`Chatbook`ACP`Common`$sessionsAccent,
            Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsCardFrame
        }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-FocusFrame"
]

(* Escape closes the open panel, then the window (which resets the store); Closed resets it too *)
VerificationTest[
    {
        awAction[ "Escape" ],
        awStore[ ][ "Panel" ],
        awAction[ "Escape" ],
        awStore[ ] === Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsDefaults,
        awAction[ "Register" ];
        awAction[ "Closed" ];
        awStore[ ] === Wolfram`Chatbook`ACP`AgentsWindow`Private`$agentsDefaults,
        awAction[ "Nonsense", 1 ]
    },
    { "ClosedPanel", None, "ClosedWindow", True, True, Missing[ "UnknownAction", { "Nonsense", 1 } ] },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Escape"
]

(* The window (pure): one per front end session, found by its TaggingRules; excluded from chat; its owner's kernel; no
   empty space to scroll to below the last card. Without an owner it is 460x560 points at magnification 0.85 where the
   front end puts it (FolderPicker.wl's acpFolderPickerGeometry with the window's size, as agentsOpenWindow places it). *)
VerificationTest[
    With[
        {
            nb = Wolfram`Chatbook`ACP`AgentsWindow`Private`acpAgentsNotebook[
                None,
                Wolfram`Chatbook`ACP`Common`acpFolderPickerGeometry[
                    None,
                    { Wolfram`Chatbook`ACP`AgentsWindow`Private`$acpAgentsWindowWidth, Wolfram`Chatbook`ACP`AgentsWindow`Private`$acpAgentsWindowHeight }
                ]
            ]
        },
        {
            Lookup[ Options @ nb, TaggingRules ],
            Lookup[ Options @ nb, { WindowTitle, Evaluator, Saveable, WindowSize, Magnification, ScrollingOptions } ],
            KeyExistsQ[ Association @ Options @ nb, WindowMargins ],
            Cases[ nb, Cell[ __, CellTags -> tag_, ___ ] :> tag, Infinity ]
        }
    ],
    {
        <| "ACPAgents" -> <| "Window" -> True, "Form" -> <| |> |>, "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |> |>,
        { "Agents", "Local", False, { 460, 560 }, 0.85, { "VerticalScrollRange" -> Fit } },
        False,
        { "ACPAgentsList", "ACPAgentsHeader" }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Notebook"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    awReset[ ];
    $acpAgentsFile = $awOldAgentsFile;
    Wolfram`Chatbook`ACP`Transcript`Private`$acpNoFrontEndLabels = $awOldLabels;
    Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None;
    acpRefreshAgentStatus[ ];
    Quiet @ DeleteDirectory[ $awScratch, DeleteContents -> True ];
    DirectoryQ @ $awScratch,
    False,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentsWindow-Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
