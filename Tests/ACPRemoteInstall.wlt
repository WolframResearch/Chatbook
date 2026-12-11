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

(* Tests for "Install on <host>" (see docs/acp-window.md, "Remote mode"): the install script of an ACP adapter
   (Remote.wl's acpRemoteInstallBody, Assets/RemoteScripts/install.sh), the meaning of its result
   (acpRemoteInstallOutcome), the button's action (UI.wl's acpInstallRemoteAgent: the claim, the run, the result applied
   or dropped) and the toolbar while it runs (Rendering.wl). Nothing here runs ssh or needs a front end: acpRemoteRun is
   replaced by a recorder, and the results are synthetic. The script itself is checked by ACPRemote.wlt's
   Remote-ScriptSyntax (dash -n) and was run on real hosts. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-LoadACPContext"
]

VerificationTest[
    $installScratch = CreateDirectory[ ];
    (* The configuration of the tests, not the developer's; restored by ACPRemoteInstall-Cleanup *)
    $acpAgentsFile = FileNameJoin @ { $installScratch, "Agents.wl" };
    Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None;

    $installSSH   = Wolfram`Chatbook`Common`acpSSHSettings[ "u@devbox" ];
    $installSetup = <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |>;
    $installNB    = NotebookObject[ "acp-remote-install-test" ];
    $installManual = "To install it yourself, run this on u@devbox: npm install -g --prefix ~/.local @agentclientprotocol/claude-agent-acp";

    (* A frame of the install script's output *)
    installFrame[ out_String, err_String: "" ] := <|
        "ExitCode"        -> 0,
        "Output"          -> StringToByteArray[ out, "UTF-8" ],
        "OutputTruncated" -> False,
        "Error"           -> StringToByteArray[ err, "UTF-8" ],
        "ErrorTruncated"  -> False
    |>;

    (* The outcome of a synthetic result of the install run: "OK", "Cancelled", or the error's main keys *)
    installOutcome[ result_Association ] := Replace[
        acpRemoteInstallOutcome[
            <| "Status" -> "OK", "Stop" -> None, "Frames" -> <| |>, "Error" -> None, result |>,
            <| "Agent" -> "Claude", "SSH" -> $installSSH, "AgentSetup" -> $installSetup |>
        ],
        e_Association :> KeyTake[ e, { "Code", "Message", "Hint", "Output", "Actions" } ]
    ];

    (* A remote window of Claude in "Error" after RemoteAgentNotFound, whose remote spec has the adapter's setup *)
    $installError = acpErrorInfo[ "RemoteAgentNotFound", None, None, <| "Agent" -> "Claude", "Host" -> "u@devbox", "AgentSetup" -> $installSetup |> ];
    installWindow[ ] := <|
        Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ $installNB, "/home/u/proj", "Claude", <| "SSHSettings" -> $installSSH |> ],
        "Status" -> "Error",
        "Error"  -> $installError,
        "Remote" -> <| "Host" -> "u@devbox", "AgentSetup" -> $installSetup |>
    |>;

    (* Evaluates eval with the test window (or the given record) as the only window record, without a front end, with
       acpRemoteRun recorded in $installRuns (instead of run) and reconnects recorded in $installReconnects *)
    withInstallWindow // Attributes = { HoldFirst };
    withInstallWindow[ eval_, window_: Automatic ] := Block[
        {
            $FrontEnd       = Null,
            $acpWindows     = <| $installNB -> Replace[ window, Automatic :> installWindow[ ] ] |>,
            acpCheckSession = True &,
            acpRemoteRun    = (AppendTo[ $installRuns, { ## } ]; "recorded") &,
            Wolfram`Chatbook`ACP`UI`Private`acpReconnectAction = (AppendTo[ $installReconnects, # ]; Null) &
        },
        $installRuns = { };
        $installReconnects = { };
        eval
    ];

    (* The button "Install on <host>" of the error view *)
    clickInstall[ ] := ChatbookAction[ "ACP", "InstallRemoteAgent", $installNB ];

    (* The continuation of the recorded run, applied to a result *)
    finishInstall[ result_Association ] := $installRuns[[ 1, 3 ]][ <| "Status" -> "OK", "Stop" -> None, "Frames" -> <| |>, "Error" -> None, result |> ];

    (* Strings in boxes *)
    installStrings[ expr_ ] := Cases[ expr, s_String :> StringTrim[ s, "\"" ], Infinity ];
    installTextQ[ expr_, text_String ] := AnyTrue[ installStrings @ expr, StringContainsQ[ #, text ] & ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Script*)

(* The script's values are single-quoted words inserted after the template was minified (no placeholder is left); the
   minimum Node.js version is Remote.wl's; the manual command of the advice is the script's npm install *)
VerificationTest[
    Module[ { body },
        body = acpRemoteInstallBody @ <| "Package" -> "@scope/pkg'x", "Bin" -> "a b" |>;
        {
            StringContainsQ[ body, "ci_pkg='@scope/pkg'\\''x'\n" ],
            StringContainsQ[ body, "ci_bin='a b'\n" ],
            StringContainsQ[ body, "[ \"$ci_major\" -ge 22 ] || cb_stop oldnode\n" ],
            StringContainsQ[ body, "npm install -g --prefix \"$HOME/.local\" \"$ci_pkg@latest\"" ],
            StringFreeQ[ body, { "@PACKAGE@", "@BIN@", "@MINNODE@", "\r" } ],
            StringEndsQ[ body, "cb_end\n" ],
            acpRemoteInstallCommand @ $installSetup
        }
    ],
    { True, True, True, True, True, True, "npm install -g --prefix ~/.local @agentclientprotocol/claude-agent-acp" },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Body"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Outcome*)

(* Success, cancellation, and each of the script's stops: Node.js or npm missing, Node.js too old (with its version and
   path), npm failed (the end of its output, CR removed), no program after the install, another stop (the prelude's
   tmpdir); every error offers the install again and a reconnect, and gives the manual command *)
VerificationTest[
    {
        installOutcome @ <| |>,
        installOutcome @ <| "Status" -> "Cancelled" |>,
        installOutcome @ <| "Stop" -> "nonode" |>,
        installOutcome[ <| "Stop" -> "nonpm" |> ][ "Code" ],
        installOutcome @ <| "Stop" -> "oldnode", "Frames" -> <| "node" -> installFrame[ "/usr/bin/node" ], "version" -> installFrame[ "v18.19.0\n" ] |> |>,
        installOutcome[ <| "Stop" -> "oldnode", "Frames" -> <| "version" -> installFrame[ "" ] |> |> ][ "Message" ],
        installOutcome @ <| "Stop" -> "npm", "Frames" -> <| "npm" -> installFrame[ "", StringRiffle[ "npm error " <> ToString[ # ] & /@ Range[ 15 ], "\r\n" ] ] |> |>,
        installOutcome @ <| "Stop" -> "nobin", "Frames" -> <| "npm" -> installFrame[ "\nchanged 108 packages in 6s\n" ] |> |>,
        installOutcome @ <| "Stop" -> "tmpdir" |>
    },
    {
        "OK",
        "Cancelled",
        <|
            "Code"    -> "RemoteInstallNoNode",
            "Message" -> "Node.js or npm was not found on u@devbox.",
            "Hint"    -> _String? (StringStartsQ[ #, "Claude's ACP adapter needs Node.js 22 or newer and npm on u@devbox." ] && StringEndsQ[ #, "\n\n" <> $installManual ] &),
            "Output"  -> None,
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>,
        "RemoteInstallNoNode",
        <|
            "Code"    -> "RemoteInstallOldNode",
            "Message" -> "Node.js v18.19.0 on u@devbox is too old for Claude's ACP adapter.",
            "Hint"    -> "It needs Node.js 22 or newer. Update Node.js on u@devbox, then try again.\n\n" <> $installManual,
            "Output"  -> "/usr/bin/node",
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>,
        "Node.js ? on u@devbox is too old for Claude's ACP adapter.",
        <|
            "Code"    -> "RemoteInstallFailed",
            "Message" -> "Couldn't install Claude's ACP adapter (claude-agent-acp) on u@devbox.",
            "Hint"    -> "npm reported an error; its output is below.\n\n" <> $installManual,
            "Output"  -> StringRiffle[ "npm error " <> ToString[ # ] & /@ Range[ 4, 15 ], "\n" ],
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>,
        <|
            "Code"    -> "RemoteInstallFailed",
            "Message" -> "Couldn't install Claude's ACP adapter (claude-agent-acp) on u@devbox.",
            "Hint"    -> "npm finished, but ~/.local/bin/claude-agent-acp is not there.\n\n" <> $installManual,
            "Output"  -> "changed 108 packages in 6s",
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>,
        <|
            "Code"    -> "RemoteInstallFailed",
            "Message" -> "Couldn't install Claude's ACP adapter (claude-agent-acp) on u@devbox.",
            "Hint"    -> $installManual,
            "Output"  -> None,
            "Actions" -> { "InstallRemoteAgent", "Reconnect" }
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Outcome-Stops"
]

(* A run that didn't end (ssh failed, timed out, ...) shows the run's own error, with the same buttons; without one, a
   generic install failure *)
VerificationTest[
    {
        installOutcome @ <| "Status" -> "SSHFailed", "Error" -> acpErrorInfo[ "SSHUnreachable", None, None, <| "Agent" -> "Claude", "Host" -> "u@devbox" |> ] |>,
        installOutcome[ <| "Status" -> "TimedOut" |> ][[ { "Code", "Actions" } ]]
    },
    {
        KeyValuePattern @ { "Code" -> "SSHUnreachable", "Actions" -> { "InstallRemoteAgent", "Reconnect" } },
        <| "Code" -> "RemoteInstallFailed", "Actions" -> { "InstallRemoteAgent", "Reconnect" } |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Outcome-RunFailed"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Action*)

(* A click claims the window ("RemoteInstall"), which stays in "Error", and starts one run of the install script, owned
   by the window, with the install's timeout; a second click while it runs does nothing *)
VerificationTest[
    withInstallWindow @ Module[ { claim },
        clickInstall[ ];
        claim = acpWindowGet[ $installNB, "RemoteInstall" ];
        clickInstall[ ];
        {
            claim,
            Length @ $installRuns,
            $installRuns[[ 1, 1 ]] === $installSSH,
            $installRuns[[ 1, 2 ]] === acpRemoteInstallBody @ $installSetup,
            Lookup[ $installRuns[[ 1, 4 ]], { "Timeout", "Owner", "Label" } ],
            acpWindowGet[ $installNB, "Status" ]
        }
    ],
    {
        <| "Agent" -> "Claude", "HostKey" -> _String, "Bin" -> "claude-agent-acp" |>,
        1,
        True,
        True,
        { 600, $installNB, "Install" },
        "Error"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Action-Claim"
]

(* Success clears the claim and reconnects; a failure clears it and becomes the window's error (no reconnect) *)
VerificationTest[
    {
        withInstallWindow[
            clickInstall[ ];
            finishInstall @ <| |>;
            { acpWindowGet[ $installNB, "RemoteInstall" ], $installReconnects, acpWindowGet[ $installNB, "Error" ] === $installError }
        ],
        withInstallWindow[
            clickInstall[ ];
            finishInstall @ <| "Stop" -> "npm", "Frames" -> <| "npm" -> installFrame[ "", "npm error code E404" ] |> |>;
            {
                acpWindowGet[ $installNB, "RemoteInstall" ],
                $installReconnects,
                acpWindowGet[ $installNB, "Status" ],
                Lookup[ acpWindowGet[ $installNB, "Error" ], { "Code", "Output", "Actions" } ]
            }
        ]
    },
    {
        { None, { $installNB }, True },
        { None, { }, "Error", { "RemoteInstallFailed", "npm error code E404", { "InstallRemoteAgent", "Reconnect" } } }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Action-Result"
]

(* A result for a window that switched agent or reconnected meanwhile is dropped (the claim is still cleared); one for
   a closed window creates no record *)
VerificationTest[
    {
        withInstallWindow[
            clickInstall[ ];
            acpWindowUpdate[ $installNB, <| #, "Agent" -> "Codex" |> & ];
            finishInstall @ <| "Stop" -> "npm" |>;
            { acpWindowGet[ $installNB, "RemoteInstall" ], $installReconnects, acpWindowGet[ $installNB, "Error" ] === $installError }
        ],
        withInstallWindow[
            clickInstall[ ];
            acpWindowUpdate[ $installNB, <| #, "Status" -> "Connecting", "Error" -> None |> & ];
            finishInstall @ <| |>;
            { acpWindowGet[ $installNB, "RemoteInstall" ], $installReconnects, acpWindowGet[ $installNB, "Error" ] }
        ],
        withInstallWindow[
            clickInstall[ ];
            $acpWindows = <| |>;
            finishInstall @ <| |>;
            { $installReconnects, $acpWindows }
        ]
    },
    {
        { None, { }, True },
        { None, { }, None },
        { { }, <| |> }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Action-Dropped"
]

(* Nothing is installed for a window without the adapter's setup (OpenCode, or a command line that replaces the
   adapter) or for a local window *)
VerificationTest[
    {
        withInstallWindow[
            clickInstall[ ];
            { $installRuns, acpWindowGet[ $installNB, "RemoteInstall" ] },
            <| installWindow[ ], "Agent" -> "OpenCode", "Remote" -> <| "Host" -> "u@devbox", "AgentSetup" -> None |> |>
        ],
        withInstallWindow[
            clickInstall[ ];
            { $installRuns, acpWindowGet[ $installNB, "RemoteInstall" ] },
            <| installWindow[ ], "Settings" -> <| |> |>
        ]
    },
    { { { }, _Missing }, { { }, _Missing } },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Action-NoSetup"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Toolbar*)

(* While the install runs, the status row says so instead of showing the error; the error's button names the host in
   its short form *)
VerificationTest[
    withInstallWindow[
        Module[ { before, during },
            before = Wolfram`Chatbook`ACP`Rendering`Private`statusContent0 @ $installNB;
            acpWindowUpdate[ $installNB, <| #, "RemoteInstall" -> <| "Agent" -> "Claude", "HostKey" -> "u@devbox", "Bin" -> "claude-agent-acp" |> |> & ];
            during = Wolfram`Chatbook`ACP`Rendering`Private`statusContent0 @ $installNB;
            {
                installTextQ[ before, "is not installed on u@devbox" ],
                installTextQ[ Wolfram`Chatbook`ACP`Rendering`Private`errorButtons[ $installError, $installNB ], "Install on devbox" ],
                installTextQ[ during, "Installing claude-agent-acp on devbox" ],
                installTextQ[ during, "is not installed" ]
            }
        ]
    ],
    { True, True, True, False },
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Toolbar"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    $acpAgentsFile = Automatic;
    Wolfram`Chatbook`ACP`AgentConfig`Private`$configCache = None;
    Quiet @ DeleteDirectory[ $installScratch, DeleteContents -> True ];
    DirectoryQ @ $installScratch,
    False,
    SameTest -> MatchQ,
    TestID   -> "ACPRemoteInstall-Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
