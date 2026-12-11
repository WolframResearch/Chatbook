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

(* Tests for the setup of the Claude and Codex adapters (ACP/AgentSetup.wl; see docs/acp-window.md, "Setting up Claude
   and Codex"): the pure parts (the Node.js archive of a system, SHASUMS256.txt, versions, the npm command line), the
   files it finds (Chatbook's Node.js, the system's, the adapter's entry), and the state machine with fake downloads and
   processes: nothing here downloads or runs anything. Each test uses its own folder as $acpAgentSetupRoot, with its own
   agents' configuration file in it. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-LoadACPContext"
]

VerificationTest[
    ClearAll[ asDownloads, asFakeDownload, asFakeRun, asFindProgram, asLastRun, asMakeNodeFolder, asNewRoot, asResetStore,
        asResult, asRuns, asSymbol, asWaitUntil, withSetupMocks ];

    $asContext  = "Wolfram`Chatbook`ACP`AgentSetup`Private`";
    asSymbol[ name_String ] := Symbol[ $asContext <> name ];
    $asLogStart = AbsoluteTime[ ];
    $asTemp     = CreateDirectory[ ];
    (* The configuration of the tests, not the developer's; restored by ACPAgentSetup-Cleanup *)
    $asSavedAgentsFile = $acpAgentsFile;
    $acpAgentsFile     = FileNameJoin @ { $asTemp, "Agents.wl" };
    $asRootCount = 0;
    asNewRoot[ ] := CreateDirectory @ FileNameJoin @ { $asTemp, "root" <> ToString[ ++$asRootCount ] };
    asResetStore[ ] := ToExpression[ $asContext <> "$setups = <| |>" ];

    (* nodejs.org's layout of a Node.js folder (the archive's, also that of a system install) *)
    $asNodeFiles = If[ $OperatingSystem === "Windows",
        { { "node.exe" }, { "node_modules", "npm", "bin", "npm-cli.js" } },
        { { "bin", "node" }, { "lib", "node_modules", "npm", "bin", "npm-cli.js" } }
    ];
    asMakeNodeFolder[ dir_String, files_: All ] := Module[ { paths },
        paths = FileNameJoin @ Prepend[ #, dir ] & /@ $asNodeFiles;
        Scan[ (CreateDirectory[ DirectoryName @ #, CreateIntermediateDirectories -> True ]; Export[ #, "", "String" ]) &, Take[ paths, files ] ];
        <| "Node" -> paths[[ 1 ]], "NpmCli" -> paths[[ 2 ]] |>
    ];
    $asPlatform = Lookup[
        <| "Windows-x86-64" -> "win-x64.zip", "Windows-ARM64" -> "win-arm64.zip", "MacOSX-x86-64" -> "darwin-x64.tar.gz",
           "MacOSX-ARM64" -> "darwin-arm64.tar.gz", "Linux-x86-64" -> "linux-x64.tar.gz", "Linux-ARM64" -> "linux-arm64.tar.gz" |>,
        $SystemID
    ];

    (* Fake process runs and downloads: recorded; tests call their continuations and handlers themselves *)
    asRuns = { };
    asFakeRun[ command_, dir_, continuation_, opts_ ] := (
        AppendTo[ asRuns, <| "Command" -> command, "Directory" -> dir, "Continuation" -> continuation, "Options" -> opts |> ];
        "fake-run-" <> ToString @ Length @ asRuns
    );
    asLastRun[ ] := Last[ asRuns, None ];
    asResult[ exit_, out_String: "", err_String: "", extra_Association: <| |> ] := <|
        "ExitCode" -> exit, "Output" -> out, "Error" -> err, "TimedOut" -> False, "TooLarge" -> False,
        "Cancelled" -> False, "StartFailed" -> False, "Duration" -> 1.5, "Arguments" -> { }, extra
    |>;
    asDownloads = { };
    $asFakeTask = TaskObject[ <| "TaskUUID" -> "acp-agent-setup-test" |> ];
    asFakeDownload[ url_, file_, progress_, finished_ ] := (
        AppendTo[ asDownloads, <| "URL" -> url, "File" -> file, "Progress" -> progress, "Finished" -> finished |> ];
        $asFakeTask
    );
    $asSystemNode = None;
    asFindProgram[ "node" ] := $asSystemNode;
    asFindProgram[ "tar" ] := "/usr/bin/tar";
    asFindProgram[ _ ] := None;

    (* Waiting with Pause lets the pump run the scheduled steps *)
    asWaitUntil // Attributes = { HoldFirst };
    asWaitUntil[ cond_, timeout_: 10 ] := Module[ { deadline = AbsoluteTime[ ] + timeout },
        While[ ! TrueQ @ cond && AbsoluteTime[ ] < deadline, Pause[ 0.05 ] ];
        TrueQ @ cond
    ];

    (* Evaluates eval with the fakes, root as the setup's folder, and the agents' configuration in root/Agents.wl *)
    withSetupMocks // Attributes = { HoldRest };
    withSetupMocks[ root_String, eval_ ] := With[ { submit = asSymbol[ "submitDownload" ] },
        asRuns = { };
        asDownloads = { };
        asResetStore[ ];
        Block[
            {
                $acpAgentSetupRoot = root,
                $acpAgentsFile     = FileNameJoin @ { root, "Agents.wl" },
                acpProcessRun      = asFakeRun,
                acpFindProgram     = asFindProgram,
                submit             = asFakeDownload
            },
            eval
        ]
    ];
    DirectoryQ @ $asTemp,
    True,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Pure Parts*)

VerificationTest[
    asSymbol[ "nodeArchivePlatform" ] /@ {
        "Windows-x86-64", "Windows-ARM64", "MacOSX-x86-64", "MacOSX-ARM64", "Linux-x86-64", "Linux-ARM64", "Linux-x86"
    },
    {
        { "win-x64", ".zip" }, { "win-arm64", ".zip" }, { "darwin-x64", ".tar.gz" }, { "darwin-arm64", ".tar.gz" },
        { "linux-x64", ".tar.gz" }, { "linux-arm64", ".tar.gz" }, None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-ArchivePlatform"
]

(* SHASUMS256.txt: the archive of the platform, not the .tar.xz, the musl build, the .7z or a file in a subfolder; a
   hash in capitals is compared in lower case; a short hash is no entry; CRLF lines work; the URL is the version's folder *)
VerificationTest[
    Module[ { text },
        text = StringRiffle[ {
            StringRepeat[ "a", 64 ] <> "  node-v24.24.0-linux-x64.tar.xz",
            StringRepeat[ "b", 64 ] <> "  node-v24.24.0-linux-x64-musl.tar.gz",
            StringRepeat[ "C", 64 ] <> "  node-v24.24.0-linux-x64.tar.gz\r",
            StringRepeat[ "d", 64 ] <> "  node-v24.24.0-win-x64.7z",
            StringRepeat[ "e", 64 ] <> "  win-x64/node.exe",
            StringRepeat[ "f", 63 ] <> "  node-v24.24.0-win-x64.zip",
            StringRepeat[ "1", 64 ] <> "  node-v24.24.0-darwin-arm64.tar.gz"
        }, "\n" ];
        asSymbol[ "parseNodeChecksums" ][ text, # ] & /@ {
            { "linux-x64", ".tar.gz" }, { "darwin-arm64", ".tar.gz" }, { "win-x64", ".zip" }, { "linux-arm64", ".tar.gz" }
        }
    ],
    {
        <|
            "Name"    -> "node-v24.24.0-linux-x64.tar.gz",
            "Version" -> "24.24.0",
            "SHA256"  -> StringRepeat[ "c", 64 ],
            "URL"     -> "https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-x64.tar.gz"
        |>,
        KeyValuePattern @ { "Name" -> "node-v24.24.0-darwin-arm64.tar.gz", "SHA256" -> StringRepeat[ "1", 64 ] },
        None,
        None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Checksums"
]

VerificationTest[
    asSymbol[ "parseNodeVersion" ] /@ { "v24.24.0\n", "  v22.0.1", "v14.17.6", "24.1.0", "node: not found", 7 },
    { { 24, 24, 0 }, { 22, 0, 1 }, { 14, 17, 6 }, None, None, None },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-NodeVersion"
]

(* node runs npm-cli.js itself (no .cmd shim), into the agent's own prefix *)
VerificationTest[
    asSymbol[ "npmInstallCommand" ][
        <| "Node" -> "C:\\N\\node.exe", "NpmCli" -> "C:\\N\\node_modules\\npm\\bin\\npm-cli.js" |>,
        "C:\\Root\\Adapters\\Claude",
        "@agentclientprotocol/claude-agent-acp"
    ],
    {
        "C:\\N\\node.exe", "C:\\N\\node_modules\\npm\\bin\\npm-cli.js", "install", "--prefix", "C:\\Root\\Adapters\\Claude",
        "--cache", _String? (StringEndsQ[ "npm-cache" ]),
        "@agentclientprotocol/claude-agent-acp@latest", "--no-audit", "--no-fund", "--loglevel=error"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-NpmCommand"
]

(* The agents' packages: the "Setup" of their definition in $acpAgents (without "DiskSpace"); None without one, or with
   one that has no "Bin" *)
VerificationTest[
    Block[
        {
            $acpAgents = <|
                $acpAgents,
                "Custom-0123456789ab" -> <| "Name" -> "Mine", "Setup" -> <| "Package" -> "@me/acp", "Bin" -> "me-acp" |> |>,
                "Custom-ba9876543210" -> <| "Name" -> "Half", "Setup" -> <| "Package" -> "@me/half" |> |>
            |>
        },
        asSymbol[ "agentSetupSpec" ] /@ { "Claude", "Codex", "OpenCode", "Custom-0123456789ab", "Custom-ba9876543210", "NoSuchAgent" }
    ],
    {
        <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |>,
        <| "Package" -> "@agentclientprotocol/codex-acp", "Bin" -> "codex-acp" |>,
        None,
        <| "Package" -> "@me/acp", "Bin" -> "me-acp" |>,
        None,
        None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-SetupSpec"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Files*)

(* Chatbook's Node.js: the newest complete folder for this system; an incomplete one (no npm-cli.js), another
   platform's and other names are ignored *)
VerificationTest[
    Module[ { root = asNewRoot[ ], node },
        node = FileNameJoin @ { root, "Node" };
        asMakeNodeFolder @ FileNameJoin @ { node, "node-v22.1.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        asMakeNodeFolder @ FileNameJoin @ { node, "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        asMakeNodeFolder[ FileNameJoin @ { node, "node-v25.0.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] }, 1 ];
        asMakeNodeFolder @ FileNameJoin @ { node, "node-v26.0.0-sunos-x64" };
        asMakeNodeFolder @ FileNameJoin @ { node, ".extract-12345678" };
        {
            withSetupMocks[ root, acpManagedNode[ ] ],
            acpManagedNode[ node, "Solaris-x86-64", $OperatingSystem ],
            withSetupMocks[ asNewRoot[ ], acpManagedNode[ ] ]
        }
    ],
    {
        KeyValuePattern @ {
            "Node"    -> _String? (StringContainsQ[ "node-v24.24.0-" ]),
            "NpmCli"  -> _String? (StringEndsQ[ "npm-cli.js" ]),
            "Version" -> "24.24.0",
            "Managed" -> True
        },
        None,
        None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-ManagedNode"
]

(* The adapter's entry: package.json's "bin" for the spec's "Bin" (an object) or a single string; None without the file *)
VerificationTest[
    Module[ { dir = asNewRoot[ ], package, write },
        package = FileNameJoin @ { dir, "node_modules", "@agentclientprotocol", "claude-agent-acp" };
        write[ bin_ ] := Developer`WriteRawJSONFile[ FileNameJoin @ { package, "package.json" }, <| "name" -> "x", "bin" -> bin |> ];
        CreateDirectory[ FileNameJoin @ { package, "dist" }, CreateIntermediateDirectories -> True ];
        write @ <| "other" -> "dist/other.js", "claude-agent-acp" -> "dist/index.js" |>;
        Export[ FileNameJoin @ { package, "dist", "index.js" }, "", "String" ];
        {
            asSymbol[ "adapterEntry" ][ dir, <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |> ],
            write[ "./dist/index.js" ];
            asSymbol[ "adapterEntry" ][ dir, <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |> ],
            write @ <| "claude-agent-acp" -> "dist/missing.js" |>;
            asSymbol[ "adapterEntry" ][ dir, <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |> ],
            asSymbol[ "adapterEntry" ][ dir, <| "Package" -> "@agentclientprotocol/codex-acp", "Bin" -> "codex-acp" |> ]
        } === {
            FileNameJoin @ { package, "dist", "index.js" },
            FileNameJoin @ { package, "dist", "index.js" },
            None,
            None
        }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-AdapterEntry"
]

(* The system's node: used when node --version says 22 or newer and npm-cli.js is next to it; never a .cmd shim, and
   no run when npm-cli.js is missing *)
VerificationTest[
    Module[ { system, found, results = <| |>, run },
        system = asMakeNodeFolder @ FileNameJoin @ { $asTemp, "system-node" };
        withSetupMocks[ asNewRoot[ ],
            $asSystemNode = system[ "Node" ];
            acpFindNode[ (found = #) & ];
            run = asLastRun[ ];
            run[ "Continuation" ][ asResult[ 0, "v24.1.0\n" ] ];
            results[ "New" ] = found;
            acpFindNode[ (found = #) & ];
            asLastRun[ ][ "Continuation" ][ asResult[ 0, "v14.17.6\n" ] ];
            results[ "Old" ] = found;
            $asSystemNode = FileNameJoin @ { DirectoryName @ system[ "Node" ], "node.cmd" };
            found = "unset";
            acpFindNode[ (found = #) & ];
            results[ "Shim" ] = found;
            $asSystemNode = FileNameJoin @ { $asTemp, "no-npm", "node.exe" };
            found = "unset";
            acpFindNode[ (found = #) & ];
            results[ "NoNpm" ] = found;
            $asSystemNode = None;
            { run[ "Command" ], Length @ asRuns, results }
        ]
    ],
    {
        { _String? (StringContainsQ[ "system-node" ]), "--version" },
        2,
        <|
            "New"   -> KeyValuePattern @ { "Version" -> "24.1.0", "Managed" -> False, "NpmCli" -> _String? (StringEndsQ[ "npm-cli.js" ]) },
            "Old"   -> None,
            "Shim"  -> None,
            "NoNpm" -> None
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-FindNode-System"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Setup*)

(* With Chatbook's Node.js the install starts at once; npm runs in the agent's prefix with node's folder first in PATH;
   success saves the command line in the agents' configuration (keeping the agent's environment), whose write tells
   the views that list agents (acpAgentsSymbol[] is bumped once) *)
VerificationTest[
    Module[ { root = asNewRoot[ ], node, state, run, package, entry, path, before },
        node = asMakeNodeFolder @ FileNameJoin @ { root, "Node", "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        withSetupMocks[ root,
            acpSetAgentConfigEntry[ "Claude", <| "Environment" -> <| "ANTHROPIC_LOG" -> "debug" |> |> ];
            state = acpStartAgentSetup[ "Claude" ];
            run = asLastRun[ ];
            path = SelectFirst[ Normal @ run[ "Options", "Environment" ], ToUpperCase @ First @ # === "PATH" & ];
            package = FileNameJoin @ { root, "Adapters", "Claude", "node_modules", "@agentclientprotocol", "claude-agent-acp" };
            CreateDirectory[ FileNameJoin @ { package, "dist" }, CreateIntermediateDirectories -> True ];
            entry = FileNameJoin @ { package, "dist", "index.js" };
            Export[ entry, "", "String" ];
            Developer`WriteRawJSONFile[ FileNameJoin @ { package, "package.json" }, <| "bin" -> <| "claude-agent-acp" -> "dist/index.js" |> |> ];
            before = ReleaseHold @ acpAgentsSymbol[ ];
            run[ "Continuation" ][ asResult[ 0, "added 125 packages in 27s" ] ];
            {
                state[ "State" ],
                run[ "Command" ] === {
                    node[ "Node" ], node[ "NpmCli" ], "install", "--prefix", FileNameJoin @ { root, "Adapters", "Claude" }, "--cache", FileNameJoin @ { root, "Adapters", "Claude", ".npm-cache" },
                    "@agentclientprotocol/claude-agent-acp@latest", "--no-audit", "--no-fund", "--loglevel=error"
                },
                run[ "Directory" ] === FileNameJoin @ { root, "Adapters", "Claude" },
                StringStartsQ[ Last @ path, DirectoryName @ node[ "Node" ] ],
                run[ "Options", "Request" ],
                acpAgentSetupState[ "Claude" ][ "State" ],
                acpAgentSetupState[ "Claude" ][ "Command" ] === { node[ "Node" ], entry },
                acpAgentConfigEntry[ "Claude" ] === <| "Environment" -> <| "ANTHROPIC_LOG" -> "debug" |>, "Command" -> { node[ "Node" ], entry } |>,
                ReleaseHold @ acpAgentsSymbol[ ] === before + 1,
                acpAgentSetupStatusText[ "Claude" ],
                (* the install's npm cache is removed afterwards, by node, without waiting *)
                MatchQ[ asLastRun[ ][ "Command" ], { node[ "Node" ], "-e", _String, FileNameJoin @ { root, "Adapters", "Claude", ".npm-cache" } } ]
            }
        ]
    ],
    {
        "Installing", True, True, True, { { "ACPAgentSetup", "Claude" }, _String }, "Done", True, True, True,
        "The Claude adapter is installed.", True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Install-ManagedNode"
]

(* npm's failures: its error output becomes the details; a timeout and a node that can't start have their own message;
   a successful npm without the entry file is a failure too *)
VerificationTest[
    Module[ { root = asNewRoot[ ], outcome },
        asMakeNodeFolder @ FileNameJoin @ { root, "Node", "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        withSetupMocks[ root,
            outcome[ result_ ] := (
                acpStartAgentSetup[ "Codex" ];
                asLastRun[ ][ "Continuation" ][ result ];
                Append[
                    KeyTake[ acpAgentSetupState[ "Codex" ], { "State", "Error", "ErrorParameters", "Detail" } ],
                    "Text" -> acpAgentSetupStatusText[ "Codex" ]
                ]
            );
            {
                outcome @ asResult[ 1, "", "npm error code E404\nnpm error 404 Not Found - GET https://registry.npmjs.org/x" ],
                outcome @ asResult[ None, "", "", <| "TimedOut" -> True |> ],
                outcome @ asResult[ None, "", "", <| "StartFailed" -> True |> ],
                outcome @ asResult[ 0, "up to date" ],
                acpAgentConfigEntry[ "Codex" ]
            }
        ]
    ],
    {
        <|
            "State" -> "Failed", "Error" -> "Install", "ErrorParameters" -> <| |>,
            "Detail" -> _String? (StringContainsQ[ "E404" ]),
            "Text" -> "npm could not install the Codex adapter. Check your internet connection and any npm proxy settings, then try again."
        |>,
        KeyValuePattern @ { "Error" -> "InstallTimeout", "Text" -> _String? (StringContainsQ[ "longer than 20 minutes" ]) },
        KeyValuePattern @ { "Error" -> "NodeStart", "ErrorParameters" -> <| "path" -> _String? (StringContainsQ[ "node-v24.24.0-" ]) |> },
        KeyValuePattern @ { "Error" -> "NoEntry", "Text" -> _String? (StringContainsQ[ "Adapters" ]) },
        None
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Install-Failures"
]

(* Without a usable Node.js: "NeedsNode"; after the confirmation SHASUMS256.txt of the latest Node.js 24, then the
   archive from its version's folder (with progress), checked, extracted by tar into a staging folder, moved into the
   Node folder, then npm with that node; the staging folders are removed *)
VerificationTest[
    Module[ { root = asNewRoot[ ], archive, hash, sums, steps = <| |>, tarRun, extracted, folder, installRun },
        withSetupMocks[ root,
            steps[ "Start" ] = acpStartAgentSetup[ "Claude" ][ "State" ];
            steps[ "NeedsText" ] = acpAgentSetupStatusText[ "Claude" ];
            acpConfirmNodeInstall[ "Claude" ];
            sums = Last @ asDownloads;
            steps[ "SumsURL" ] = sums[ "URL" ];
            steps[ "Phase1" ] = Lookup[ acpAgentSetupState[ "Claude" ], { "State", "Phase" } ];
            hash = Hash[ ByteArray @ ToCharacterCode[ "fake archive" ], "SHA256", "HexString" ];
            Export[ sums[ "File" ], hash <> "  node-v24.99.0-" <> $asPlatform <> "\n", "String" ];
            sums[ "Finished" ][ <| "StatusCode" -> 200, "File" -> sums[ "File" ] |> ];
            asWaitUntil[ Length @ asDownloads === 2 ];
            archive = Last @ asDownloads;
            steps[ "ArchiveURL" ] = archive[ "URL" ];
            archive[ "Progress" ][ <| "ByteCountDownloaded" -> 40, "ByteCountTotal" -> 100 |> ];
            steps[ "Progress" ] = acpAgentSetupStatusText[ "Claude" ];
            BinaryWrite[ archive[ "File" ], ToCharacterCode[ "fake archive" ] ]; Close @ archive[ "File" ];
            archive[ "Finished" ][ <| "StatusCode" -> 200, "File" -> archive[ "File" ] |> ];
            asWaitUntil[ Length @ asRuns === 1 ];
            tarRun = asLastRun[ ];
            steps[ "Extracting" ] = acpAgentSetupStatusText[ "Claude" ];
            extracted = tarRun[ "Command" ][[ -1 ]];
            folder = "node-v24.99.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ];
            asMakeNodeFolder @ FileNameJoin @ { extracted, folder };
            tarRun[ "Continuation" ][ asResult[ 0 ] ];
            installRun = asLastRun[ ];
            {
                steps,
                tarRun[ "Command" ][[ 2 ;; 4 ]] === { "-xf", archive[ "File" ], "-C" },
                FileNames[ ".*", FileNameJoin @ { root, "Node" } ],
                acpAgentSetupState[ "Claude" ][ "State" ],
                acpAgentSetupState[ "Claude" ][ "Node" ][ "Managed" ],
                First @ installRun[ "Command" ] === FileNameJoin @ Join[ { root, "Node", folder }, First @ $asNodeFiles ]
            }
        ]
    ],
    {
        <|
            "Start"      -> "NeedsNode",
            "NeedsText"  -> "Chatbook needs Node.js 22 or newer. Download Node.js 24 LTS from nodejs.org into Chatbook's folder (about 110 MB)? Your system Node.js is not changed.",
            "SumsURL"    -> "https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt",
            "Phase1"     -> { "DownloadingNode", "Checksums" },
            "ArchiveURL" -> "https://nodejs.org/dist/v24.99.0/node-v24.99.0-" <> $asPlatform,
            "Progress"   -> "Downloading Node.js\[Ellipsis] 40%",
            "Extracting" -> "Extracting Node.js\[Ellipsis]"
        |>,
        True,
        { },
        "Installing",
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-NodeDownload"
]

(* An archive that doesn't match its checksum is deleted and never extracted; a failed download says what failed *)
VerificationTest[
    Module[ { root = asNewRoot[ ], sums, archive, results = <| |> },
        withSetupMocks[ root,
            acpStartAgentSetup[ "Claude" ];
            acpConfirmNodeInstall[ "Claude" ];
            sums = Last @ asDownloads;
            Export[ sums[ "File" ], StringRepeat[ "0", 64 ] <> "  node-v24.99.0-" <> $asPlatform <> "\n", "String" ];
            sums[ "Finished" ][ <| "StatusCode" -> 200, "File" -> sums[ "File" ] |> ];
            asWaitUntil[ Length @ asDownloads === 2 ];
            archive = Last @ asDownloads;
            Export[ archive[ "File" ], "tampered", "String" ];
            archive[ "Finished" ][ <| "StatusCode" -> 200, "File" -> archive[ "File" ] |> ];
            asWaitUntil[ acpAgentSetupState[ "Claude" ][ "State" ] === "Failed" ];
            results[ "Checksum" ] = KeyTake[ acpAgentSetupState[ "Claude" ], { "State", "Error" } ];
            results[ "ArchiveKept" ] = FileExistsQ @ archive[ "File" ];
            results[ "Runs" ] = Length @ asRuns;

            acpStartAgentSetup[ "Claude" ];
            acpConfirmNodeInstall[ "Claude" ];
            sums = Last @ asDownloads;
            sums[ "Finished" ][ <| "StatusCode" -> 404, "File" -> sums[ "File" ] |> ];
            asWaitUntil[ acpAgentSetupState[ "Claude" ][ "State" ] === "Failed" ];
            results[ "Download" ] = KeyTake[ acpAgentSetupState[ "Claude" ], { "State", "Error", "Detail" } ];
            results
        ]
    ],
    <|
        "Checksum"    -> <| "State" -> "Failed", "Error" -> "Checksum" |>,
        "ArchiveKept" -> False,
        "Runs"        -> 0,
        "Download"    -> <| "State" -> "Failed", "Error" -> "Download", "Detail" -> "https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt: HTTP status 404" |>
    |>,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-NodeDownload-Failures"
]

(* A Node.js question answered after another setup downloaded Node.js (here: its folder appears meanwhile) installs
   with that Node.js at once and downloads nothing *)
VerificationTest[
    Module[ { root = asNewRoot[ ], node, results = <| |> },
        withSetupMocks[ root,
            results[ "Start" ] = acpStartAgentSetup[ "Claude" ][ "State" ];
            node = asMakeNodeFolder @ FileNameJoin @ { root, "Node", "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
            results[ "Confirm" ] = acpConfirmNodeInstall[ "Claude" ][ "State" ];
            results[ "Downloads" ] = Length @ asDownloads;
            results[ "Install" ] = Take[ asLastRun[ ][ "Command" ], 3 ] === { node[ "Node" ], node[ "NpmCli" ], "install" };
            results[ "Managed" ] = acpAgentSetupState[ "Claude" ][ "Node", "Managed" ];
            results
        ]
    ],
    <| "Start" -> "NeedsNode", "Confirm" -> "Installing", "Downloads" -> 0, "Install" -> True, "Managed" -> True |>,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-ConfirmNodeInstall-NodeAppeared"
]

(* Cancel: the runner's request token no longer matches (the runner kills the process at its next poll), and steps of
   the cancelled attempt that arrive later change nothing; a second Start while one runs starts nothing *)
VerificationTest[
    Module[ { root = asNewRoot[ ], run, results = <| |>, sums },
        asMakeNodeFolder @ FileNameJoin @ { root, "Node", "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        withSetupMocks[ root,
            acpStartAgentSetup[ "Claude" ];
            acpStartAgentSetup[ "Claude" ];
            results[ "Runs" ] = Length @ asRuns;
            run = asLastRun[ ];
            results[ "RunningQ" ] = acpAgentSetupRunningQ[ "Claude" ];
            results[ "Cancel" ] = acpCancelAgentSetup[ "Claude" ][ "State" ];
            results[ "Killed" ] = acpRunCancelledQ[ None, run[ "Options", "Request" ] ];
            run[ "Continuation" ][ asResult[ 0, "added 1 package" ] ];
            results[ "AfterLate" ] = acpAgentSetupState[ "Claude" ][ "State" ];
            results[ "Saved" ] = acpAgentConfigEntry[ "Claude" ];
            results[ "Text" ] = acpAgentSetupStatusText[ "Claude" ];

            (* during a download *)
            DeleteDirectory[ FileNameJoin @ { root, "Node" }, DeleteContents -> True ];
            acpStartAgentSetup[ "Codex" ];
            acpConfirmNodeInstall[ "Codex" ];
            sums = Last @ asDownloads;
            acpCancelAgentSetup[ "Codex" ];
            results[ "StagingLeft" ] = FileNames[ ".*", FileNameJoin @ { root, "Node" } ];
            sums[ "Finished" ][ <| "StatusCode" -> 200, "File" -> sums[ "File" ] |> ];
            Pause[ 0.5 ];
            results[ "Downloads" ] = Length @ asDownloads;
            results[ "Codex" ] = acpAgentSetupState[ "Codex" ][ "State" ];
            results
        ]
    ],
    <|
        "Runs"        -> 1,
        "RunningQ"    -> True,
        "Cancel"      -> "Cancelled",
        "Killed"      -> True,
        "AfterLate"   -> "Cancelled",
        "Saved"       -> None,
        "Text"        -> "Setup was cancelled.",
        "StagingLeft" -> { },
        "Downloads"   -> 1,
        "Codex"       -> "Cancelled"
    |>,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Cancel"
]

VerificationTest[
    { acpStartAgentSetup[ "OpenCode" ], acpAgentSetupState[ "OpenCode" ], acpAgentSetupStatusText[ "OpenCode" ] },
    { Failure[ "NoAgentSetup", KeyValuePattern[ "Agent" -> "OpenCode" ] ], <| "State" -> "Idle" |>, None },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-NoSetup"
]

(* Every failure code of AgentSetup.wl has its message *)
VerificationTest[
    Module[ { source, codes },
        source = ReadString @ FileNameJoin @ { DirectoryName[ $TestFileName, 2 ], "Source", "Chatbook", "ACP", "AgentSetup.wl" };
        codes  = Union @ StringCases[ source, "setupFailed[ s, \"" ~~ code: WordCharacter.. ~~ "\"" :> code ];
        { Length @ codes > 5, Select[ codes, ! KeyExistsQ[ $acpAgentSetupStrings, "AgentSetupError" <> # ] & ] }
    ],
    { True, { } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-ErrorStrings"
]

(* The change symbol exists and a state change marks it for the pump *)
VerificationTest[
    Module[ { root = asNewRoot[ ], before },
        asMakeNodeFolder @ FileNameJoin @ { root, "Node", "node-v24.24.0-" <> StringDelete[ $asPlatform, ".zip" | ".tar.gz" ] };
        withSetupMocks[ root,
            before = ReleaseHold @ acpAgentSetupSymbol[ ];
            acpStartAgentSetup[ "Claude" ];
            asWaitUntil[ ReleaseHold @ acpAgentSetupSymbol[ ] =!= before, 5 ];
            { acpAgentSetupSymbol[ ], ReleaseHold @ acpAgentSetupSymbol[ ] =!= before }
        ]
    ],
    { HoldComplete[ _Symbol ], True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-ChangeSymbol"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)

VerificationTest[
    Select[
        Internal`BagPart[ Wolfram`Chatbook`ACP`Common`$acpDebugLog, All ],
        #[ "Time" ] >= $asLogStart && MemberQ[ { "Message", "Uncaught" }, #[ "Where" ] ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-DebugLog"
]

VerificationTest[
    asResetStore[ ];
    $acpAgentsFile = $asSavedAgentsFile;
    DeleteDirectory[ $asTemp, DeleteContents -> True ];
    DirectoryQ @ $asTemp,
    False,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentSetup-Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
