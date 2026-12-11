(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`AgentSetup`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ACP`Common`" ];

(* Setup of the agents that are npm packages (see docs/acp-window.md, "Setting up Claude and Codex"): the Claude and
   Codex ACP adapters are installed with npm into Chatbook's own folder, one npm prefix per agent
   (<root>/Adapters/<id>), and started as {node, <the package's bin entry>}, never through npm's .cmd shims. Node.js
   (22 or newer, with npm) is the system's when it is new enough; otherwise, once the user agrees, the portable Node.js
   24 LTS is downloaded from nodejs.org into <root>/Node (checked against SHASUMS256.txt). <root> is
   ChatbookFilesDirectory["ACP"], or $acpAgentSetupRoot (tests).

   A setup is a small state machine per agent ID in the store $setups, which the Agents window shows (it tracks
   acpAgentSetupSymbol[]): "Idle" -> "CheckingNode" -> ("NeedsNode" -> "DownloadingNode" ->) "Installing" -> "Done",
   or "Failed" / "Cancelled". How this follows the runtime rules (R1-R8 in docs/acp-window.md, "Threading rules"):
   * Nothing blocks (R1): downloads are URLDownloadSubmit tasks; node --version, tar and npm run in Git.wl's process
     runner (acpProcessRun), polled by the pump. Two steps run in the kernel: the SHA-256 of the Node.js archive
     (FileHash of the 38 MB archive: 0.6 s on Windows here, 1.2 s right after the download, which the virus scanner
     reads too) and moving the extracted folder into place (a rename), once per Node.js download, in the pump.
   * The download handlers are interrupts (R2, R3): isolated, they only note progress or schedule the next step
     (acpSchedule). The steps and the runner's continuations run isolated in the pump.
   * Every step belongs to one attempt (its "Token"): a step of an attempt that was cancelled or replaced does nothing,
     and Cancel kills a running process through the runner's request token (acpSetCurrentRequest). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$acpAgentSetupRoot = Automatic; (* the folder of the Node and Adapters folders; Automatic: ChatbookFilesDirectory["ACP"] *)

$nodeMajorVersion   = 24; (* the Node.js that is downloaded *)
$minimumNodeVersion = 22; (* the oldest system Node.js that is used (claude-agent-acp's "engines") *)
$nodeDistURL        = "https://nodejs.org/dist/";
$nodeChecksumsURL  := $nodeDistURL <> "latest-v" <> ToString @ $nodeMajorVersion <> ".x/SHASUMS256.txt";

$versionTimeout   = 15;        (* seconds of node --version *)
$cacheRemovalTimeout = 300;   (* seconds of removing an install's npm cache *)
$extractTimeout   = 300;       (* seconds of extracting the Node.js archive *)
$installTimeout   = 1200;      (* seconds of npm install (the Claude adapter downloads about 300 MB) *)
$installMaxOutput = 8 * 2^20;  (* bytes of npm's output (it writes little with --loglevel=error) *)
$installErrorKept = 2^16;      (* bytes of the end of npm's standard error that are kept *)
$detailLength     = 4000;      (* characters of a failure's details (the end of the output) *)

(* Connecting is bounded; reading is bounded only generously (a slow connection), since Cancel stops a stalled one *)
$downloadTimeConstraint = <| "Connecting" -> 30, "Reading" -> 1800 |>;

(* The agents' "Setup" if their definition in $acpAgents has none (the registry's values, see DESIGN.md) *)
$defaultAgentSetups = <|
    "Claude" -> <| "Package" -> "@agentclientprotocol/claude-agent-acp", "Bin" -> "claude-agent-acp" |>,
    "Codex"  -> <| "Package" -> "@agentclientprotocol/codex-acp"       , "Bin" -> "codex-acp"        |>
|>;

(* The Node.js archive of each system: nodejs.org's platform name and the archive's extension *)
$nodeArchivePlatforms = <|
    "Windows-x86-64" -> { "win-x64"     , ".zip"    },
    "Windows-ARM64"  -> { "win-arm64"   , ".zip"    },
    "MacOSX-x86-64"  -> { "darwin-x64"  , ".tar.gz" },
    "MacOSX-ARM64"   -> { "darwin-arm64", ".tar.gz" },
    "Linux-x86-64"   -> { "linux-x64"   , ".tar.gz" },
    "Linux-ARM64"    -> { "linux-arm64" , ".tar.gz" }
|>;

$$runningState = "CheckingNode" | "NeedsNode" | "DownloadingNode" | "Installing";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Strings*)

(* English defaults for the strings of this file (see acpLabel in Transcript.wl). Every key must also be in the .tr
   files as "ACP" <> key (checked by Tests/ACPWindow.wlt). *)
$acpAgentSetupStrings = <|
    "AgentSetupCheckingNode"           -> "Looking for Node.js\[Ellipsis]",
    "AgentSetupNeedsNode"              -> "Chatbook needs Node.js 22 or newer. Download Node.js 24 LTS from nodejs.org into Chatbook's folder (about 110 MB)? Your system Node.js is not changed.",
    "AgentSetupDownloadingNode"        -> "Downloading Node.js\[Ellipsis]",
    "AgentSetupDownloadingNodePercent" -> "Downloading Node.js\[Ellipsis] `percent`%",
    "AgentSetupExtractingNode"         -> "Extracting Node.js\[Ellipsis]",
    "AgentSetupInstalling"             -> "Installing the `agent` adapter\[Ellipsis] This can take a few minutes.",
    "AgentSetupDone"                   -> "The `agent` adapter is installed.",
    "AgentSetupCancelled"              -> "Setup was cancelled.",
    "AgentSetupErrorDownload"          -> "Node.js could not be downloaded from nodejs.org. Check your internet connection, then try again.",
    "AgentSetupErrorNoArchive"         -> "nodejs.org has no Node.js 24 for this computer (`system`). Install Node.js 22 or newer yourself, then try again.",
    "AgentSetupErrorChecksum"          -> "The Node.js download did not match its SHA-256 checksum, so it was deleted. Try again.",
    "AgentSetupErrorExtract"           -> "Node.js could not be extracted into `folder`. Check that the disk has room and that the folder can be written, then try again.",
    "AgentSetupErrorNodeStart"         -> "Node.js could not be started (`path`). Try again, or install Node.js 22 or newer yourself.",
    "AgentSetupErrorInstall"           -> "npm could not install the `agent` adapter. Check your internet connection and any npm proxy settings, then try again.",
    "AgentSetupErrorInstallTimeout"    -> "Installing the `agent` adapter took longer than `minutes` minutes and was stopped. Try again.",
    "AgentSetupErrorNoEntry"           -> "npm finished, but the program of the `agent` adapter was not found in `folder`. Try again.",
    "AgentSetupErrorConfig"            -> "The `agent` adapter was installed, but its command line could not be saved. Try again."
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Store*)

(* Agent ID -> the record of its latest setup:
     "State"           -> "Idle" | "CheckingNode" | "NeedsNode" | "DownloadingNode" | "Installing" | "Done" | "Failed" |
                          "Cancelled"
     "Phase"           -> "Checksums" | "Archive" | "Extracting" (in "DownloadingNode")
     "Progress"        -> the fraction of the archive downloaded, or None
     "Error"           -> the failure's code ("Download", "NoArchive", "Checksum", "Extract", "NodeStart", "Install",
                          "InstallTimeout", "NoEntry", "Config"; the key of its message is "AgentSetupError" <> code),
                          "ErrorParameters" -> the message's parameters, "Detail" -> the end of the output, or None
     "Node"            -> the Node.js used (see acpFindNode), once found
     "Command"         -> the adapter's command line ("Done")
   and the attempt's own keys: "Token", "Spec" (the package), "Task" (a running download).
   Not reset if this file is reloaded during development. *)
If[ ! AssociationQ @ $setups, $setups = <| |> ];

$idleRecord = <| "State" -> "Idle" |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentSetupState*)
acpAgentSetupState // beginDefinition;
acpAgentSetupState[ id_String ] := Lookup[ $setups, id, $idleRecord ];
acpAgentSetupState // endDefinition;


acpAgentSetupRunningQ // beginDefinition;
acpAgentSetupRunningQ[ id_String ] := MatchQ[ acpAgentSetupState[ id ][ "State" ], $$runningState ];
acpAgentSetupRunningQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentSetupSymbol*)

(* The change symbol of every setup's state (HoldComplete[sym], for acpTrackedDynamic), bumped by the pump after each
   change. Like the folder picker's symbols it is an entity symbol whose "turn" is not a turn ("ACPAgentSetup"), so no
   turn's finalization drops it. A window that shows it must call this before it is put in the front end (the front end
   does not track symbols created while it evaluates a DestroyAfterEvaluation DynamicBox, see State.wl). *)
acpAgentSetupSymbol // beginDefinition;
acpAgentSetupSymbol[ ] := acpEntitySymbol[ "ACPAgentSetup", "State" ];
acpAgentSetupSymbol // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Updates*)

(* f gets the agent's record and gives the new one (PreemptProtect: the download handlers change it too) *)
setupUpdate // beginDefinition;

setupUpdate[ id_String, f_ ] := (
    PreemptProtect[ $setups[ id ] = f @ Lookup[ $setups, id, $idleRecord ] ];
    acpMarkDirty[ "ACPAgentSetup", { "State" } ]
);

setupUpdate // endDefinition;


(* Changes the record of the attempt s, if it is still the agent's current attempt *)
setupSet // beginDefinition;

setupSet[ s_Association, changes_Association ] :=
    setupUpdate[ s[ "Agent" ], If[ #[ "Token" ] === s[ "Token" ], <| #, changes |>, # ] & ];

setupSet // endDefinition;


currentQ // beginDefinition;
currentQ[ s_Association ] := Lookup[ acpAgentSetupState @ s[ "Agent" ], "Token", None ] === s[ "Token" ];
currentQ // endDefinition;


(* The request key of the agent's processes in Git.wl's runner: acpSetCurrentRequest[key, other] kills them *)
requestKey // beginDefinition;
requestKey[ s_Association ] := { "ACPAgentSetup", s[ "Agent" ] };
requestKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Folders*)
setupRoot // beginDefinition;
setupRoot[ ] := Replace[ $acpAgentSetupRoot, Except[ _String ] :> ChatbookFilesDirectory[ "ACP", "EnsureDirectory" -> False ] ];
setupRoot // endDefinition;

nodeRoot // beginDefinition;
nodeRoot[ ] := FileNameJoin @ { setupRoot[ ], "Node" };
nodeRoot // endDefinition;

adapterDirectory // beginDefinition;
adapterDirectory[ id_String ] := FileNameJoin @ { setupRoot[ ], "Adapters", id };
adapterDirectory // endDefinition;


ensureDirectory // beginDefinition;
ensureDirectory[ dir_String ] := (Quiet @ CreateDirectory[ dir, CreateIntermediateDirectories -> True ]; DirectoryQ @ dir);
ensureDirectory // endDefinition;


deleteDirectory // beginDefinition;
deleteDirectory[ dir_String ] := If[ DirectoryQ @ dir, Quiet @ DeleteDirectory[ dir, DeleteContents -> True ] ];
deleteDirectory // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Node.js*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Layout*)

(* The node executable and npm-cli.js of a Node.js folder (as in nodejs.org's archives) *)
nodeFolderFiles // beginDefinition;
nodeFolderFiles[ dir_String, "Windows" ] := FileNameJoin /@ { { dir, "node.exe" }, { dir, "node_modules", "npm", "bin", "npm-cli.js" } };
nodeFolderFiles[ dir_String, _ ] := FileNameJoin /@ { { dir, "bin", "node" }, { dir, "lib", "node_modules", "npm", "bin", "npm-cli.js" } };
nodeFolderFiles // endDefinition;


(* npm-cli.js next to a node executable: <dir>\node_modules\npm on Windows, <dir>/../lib/node_modules/npm elsewhere
   (also for Homebrew's and nvm's node, whose bin and lib folders are siblings) *)
npmCliNextTo // beginDefinition;
npmCliNextTo[ node_String, "Windows" ] := FileNameJoin @ { DirectoryName @ node, "node_modules", "npm", "bin", "npm-cli.js" };
npmCliNextTo[ node_String, _ ] := FileNameJoin @ { DirectoryName[ node, 2 ], "lib", "node_modules", "npm", "bin", "npm-cli.js" };
npmCliNextTo // endDefinition;


(* {platform, extension} of the Node.js archive for a $SystemID, or None *)
nodeArchivePlatform // beginDefinition;
nodeArchivePlatform[ systemID_String ] := Lookup[ $nodeArchivePlatforms, systemID, None ];
nodeArchivePlatform // endDefinition;


(* "v24.24.0" -> { 24, 24, 0 }; None if it is not a version *)
parseNodeVersion // beginDefinition;

parseNodeVersion[ text_String ] := Replace[
    StringCases[ StringTrim @ text, StartOfString ~~ "v" ~~ v: (DigitCharacter.. ~~ "." ~~ DigitCharacter.. ~~ "." ~~ DigitCharacter..) :> v, 1 ],
    { { v_String } :> FromDigits /@ StringSplit[ v, "." ], _ :> None }
];

parseNodeVersion[ _ ] := None;

parseNodeVersion // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpManagedNode*)

(* The Node.js that Chatbook downloaded, as for acpFindNode (the newest complete folder for this system in <root>/Node),
   or None. File checks only. *)
acpManagedNode // beginDefinition;

acpManagedNode[ ] := acpManagedNode[ nodeRoot[ ], $SystemID, $OperatingSystem ];

acpManagedNode[ root_String, systemID_String, os_String ] := Module[ { platform, nodes },
    platform = nodeArchivePlatform @ systemID;
    If[ platform === None || ! DirectoryQ @ root, Return[ None, Module ] ];
    nodes = Select[
        managedNodeFolder[ #, os ] & /@ FileNames[ "node-v*-" <> First @ platform, root ],
        AssociationQ
    ];
    If[ nodes === { }, None, First @ MaximalBy[ nodes, #[ "VersionNumbers" ] &, 1 ] ]
];

acpManagedNode // endDefinition;


managedNodeFolder // beginDefinition;

managedNodeFolder[ dir_String, os_String ] := Module[ { version, node, npm },
    version = parseNodeVersion @ First[
        StringCases[ FileNameTake @ dir, StartOfString ~~ "node-" ~~ v: ("v" ~~ (DigitCharacter | ".")..) ~~ "-" :> v, 1 ],
        ""
    ];
    { node, npm } = nodeFolderFiles[ dir, os ];
    If[ ListQ @ version && acpExecutableFileQ @ node && FileExistsQ @ npm,
        <|
            "Node"           -> node,
            "NpmCli"         -> npm,
            "Version"        -> StringRiffle[ ToString /@ version, "." ],
            "VersionNumbers" -> version,
            "Managed"        -> True
        |>,
        None
    ]
];

managedNodeFolder // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpFindNode*)

(* acpFindNode[continuation] finds a usable Node.js and calls continuation[node] (at once, or in the pump), with
     <| "Node" -> executable, "NpmCli" -> npm-cli.js, "Version" -> "24.24.0", "Managed" -> True | False |>
   or None: Chatbook's own Node.js (acpManagedNode), else the system's node (acpFindProgram: PATH and the usual
   folders), if node --version (run asynchronously) says 22 or newer and npm-cli.js is next to it. Never a .cmd or .bat
   shim: Node.js won't spawn them without a shell, and cmd.exe mangles arguments. *)
acpFindNode // beginDefinition;

acpFindNode[ continuation_ ] := Module[ { managed, node, npm },
    managed = acpManagedNode[ ];
    If[ AssociationQ @ managed, Return[ continuation @ managed, Module ] ];
    node = acpFindProgram[ "node" ];
    If[ ! StringQ @ node || MemberQ[ { "cmd", "bat" }, ToLowerCase @ FileExtension @ node ],
        Return[ continuation @ None, Module ]
    ];
    npm = npmCliNextTo[ node, $OperatingSystem ];
    If[ ! FileExistsQ @ npm,
        acpLog[ "AgentSetupSystemNode", <| "Node" -> node, "Usable" -> False, "Reason" -> "NoNpmCli" |> ];
        Return[ continuation @ None, Module ]
    ];
    acpProcessRun[
        { node, "--version" },
        $HomeDirectory,
        systemNodeChecked[ continuation, node, npm, # ] &,
        <| "Timeout" -> $versionTimeout |>
    ];
];

acpFindNode // endDefinition;


systemNodeChecked // beginDefinition;

systemNodeChecked[ continuation_, node_String, npm_String, result_Association ] := Module[ { version, usable },
    version = If[ result[ "ExitCode" ] === 0, parseNodeVersion @ result[ "Output" ], None ];
    usable  = ListQ @ version && First @ version >= $minimumNodeVersion;
    acpLog[ "AgentSetupSystemNode", <| "Node" -> node, "Version" -> version, "Usable" -> usable |> ];
    continuation @ If[ usable,
        <| "Node" -> node, "NpmCli" -> npm, "Version" -> StringRiffle[ ToString /@ version, "." ], "Managed" -> False |>,
        None
    ]
];

systemNodeChecked // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*SHASUMS256.txt*)

(* The archive for a platform ({platform, extension}) in the text of SHASUMS256.txt ("<sha256>  <file>" lines):
   <| "Name", "Version", "SHA256", "URL" |> (the URL of its version's folder, which does not move like latest-v24.x),
   or None *)
parseNodeChecksums // beginDefinition;

parseNodeChecksums[ text_String, { platform_String, extension_String } ] := FirstCase[
    StringCases[
        StringSplit[ text, "\n" ],
        StartOfString ~~ hash: Repeated[ HexadecimalCharacter, { 64 } ] ~~ Whitespace ~~
            name: ("node-v" ~~ version: (DigitCharacter.. ~~ "." ~~ DigitCharacter.. ~~ "." ~~ DigitCharacter..) ~~
                "-" ~~ platform ~~ extension) ~~ WhitespaceCharacter... ~~ EndOfString :>
            <|
                "Name"    -> name,
                "Version" -> version,
                "SHA256"  -> ToLowerCase @ hash,
                "URL"     -> $nodeDistURL <> "v" <> version <> "/" <> name
            |>
    ],
    { entry_Association } :> entry,
    None
];

parseNodeChecksums // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Adapters*)

(* <| "Package", "Bin" |> of an agent that is set up with npm, or None *)
agentSetupSpec // beginDefinition;

agentSetupSpec[ id_String ] := Replace[
    Lookup[ Replace[ Lookup[ $acpAgents, id, <| |> ], Except[ _Association ] -> <| |> ], "Setup", None ],
    {
        spec: KeyValuePattern @ { "Package" -> _String, "Bin" -> _String } :> KeyTake[ spec, { "Package", "Bin" } ],
        _ :> Lookup[ $defaultAgentSetups, id, None ]
    }
];

agentSetupSpec // endDefinition;


agentName // beginDefinition;
agentName[ id_String ] := Replace[ Lookup[ Replace[ Lookup[ $acpAgents, id, <| |> ], Except[ _Association ] -> <| |> ], "Name", id ], Except[ _String ] -> id ];
agentName // endDefinition;


(* The npm install of a package into a prefix (npm-cli.js run by node itself, see acpFindNode), with npm's cache in the
   prefix too, removed when the install ends (removeNpmCache): the user's own npm cache is not changed, and the
   downloads (about 200 MB per adapter) are not kept *)
npmInstallCommand // beginDefinition;

npmInstallCommand[ node_Association, dir_String, package_String ] := {
    node[ "Node" ],
    node[ "NpmCli" ],
    "install",
    "--prefix",
    dir,
    "--cache",
    npmCacheDirectory @ dir,
    package <> "@latest",
    "--no-audit",
    "--no-fund",
    "--loglevel=error"
};

npmInstallCommand // endDefinition;


npmCacheDirectory // beginDefinition;
npmCacheDirectory[ dir_String ] := FileNameJoin @ { dir, ".npm-cache" };
npmCacheDirectory // endDefinition;


(* Removes the npm cache of an install, with node (no shell, the same on every system), without waiting: the kernel
   would block for seconds on its thousands of files. A cache that is left (a cancelled install, or a failed
   removal) is used and removed by the next install. *)
removeNpmCache // beginDefinition;

removeNpmCache[ s_Association ] := acpProcessRun[
    { s[ "Node", "Node" ], "-e", "require('fs').rmSync(process.argv[1], {recursive: true, force: true})", npmCacheDirectory @ s[ "Directory" ] },
    s[ "Directory" ],
    Null &,
    <| "Timeout" -> $cacheRemovalTimeout |>
];

removeNpmCache // endDefinition;


(* The environment of npm: the kernel's, with node's folder first in PATH, so that the scripts of packages run this
   node (a system node on PATH may be too old) *)
nodeEnvironment // beginDefinition;

nodeEnvironment[ node_Association ] := Module[ { env, key },
    env = acpInheritedEnvironment[ ];
    (* Windows names it "Path"; a second variable that differs only in case would be ambiguous *)
    key = SelectFirst[ Keys @ env, ToUpperCase @ # === "PATH" &, "PATH" ];
    Append[
        env,
        key -> StringRiffle[
            DeleteCases[ { DirectoryName @ node[ "Node" ], Lookup[ env, key, "" ] }, "" ],
            If[ $OperatingSystem === "Windows", ";", ":" ]
        ]
    ]
];

nodeEnvironment // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAdapterEntry*)

(* The entry file of an agent's installed package (its package.json's "bin" for the spec's "Bin", or its only "bin"),
   or None. A package.json read; nothing else. *)
acpAdapterEntry // beginDefinition;

acpAdapterEntry[ id_String ] := With[ { spec = agentSetupSpec @ id },
    If[ AssociationQ @ spec, adapterEntry[ adapterDirectory @ id, spec ], None ]
];

acpAdapterEntry // endDefinition;


adapterEntry // beginDefinition;

adapterEntry[ dir_String, spec_Association ] := Module[ { packageDir, json, bin, entry },
    packageDir = FileNameJoin @ Join[ { dir, "node_modules" }, StringSplit[ spec[ "Package" ], "/" ] ];
    json = Quiet @ Developer`ReadRawJSONFile @ FileNameJoin @ { packageDir, "package.json" };
    bin  = Replace[ Lookup[ Replace[ json, Except[ _Association ] -> <| |> ], "bin", None ], b_Association :> Lookup[ b, spec[ "Bin" ], None ] ];
    If[ ! StringQ @ bin, Return[ None, Module ] ];
    entry = FileNameJoin @ Prepend[ StringSplit[ StringDelete[ bin, StartOfString ~~ "./" ], "/" ], packageDir ];
    If[ FileExistsQ @ entry, entry, None ]
];

adapterEntry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpManagedAdapterCommand*)

(* {node, entry} of an agent installed with Chatbook's own Node.js, or None (file checks only). After a setup with the
   system's Node.js the command line is in the agent's configuration (acpSetAgentConfigEntry) instead. *)
acpManagedAdapterCommand // beginDefinition;

acpManagedAdapterCommand[ id_String ] := Module[ { node, entry },
    node  = acpManagedNode[ ];
    entry = If[ AssociationQ @ node, acpAdapterEntry @ id, None ];
    If[ StringQ @ entry, { node[ "Node" ], entry }, None ]
];

acpManagedAdapterCommand // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Setup*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpStartAgentSetup*)

(* Starts the setup of an agent (again, also after "Done": npm then installs the latest version), unless one runs.
   Gives the agent's state, or a Failure for an agent that is not installed with npm. *)
acpStartAgentSetup // beginDefinition;

acpStartAgentSetup[ id_String ] := Module[ { spec, s },
    spec = agentSetupSpec @ id;
    If[ ! AssociationQ @ spec,
        Return[ Failure[ "NoAgentSetup", <| "MessageTemplate" -> "`1` is not set up by Chatbook.", "MessageParameters" -> { id }, "Agent" -> id |> ], Module ]
    ];
    If[ acpAgentSetupRunningQ @ id, Return[ acpAgentSetupState @ id, Module ] ];
    s = <| "Agent" -> id, "Token" -> StringTake[ CreateUUID[ ], 8 ], "Spec" -> spec |>;
    setupUpdate[ id, <| "State" -> "CheckingNode", "Token" -> s[ "Token" ], "Spec" -> spec |> & ];
    acpLog[ "AgentSetupStart", <| "Agent" -> id, "Package" -> spec[ "Package" ] |> ];
    acpFindNode[ nodeFound[ s, # ] & ];
    acpAgentSetupState @ id
];

acpStartAgentSetup // endDefinition;


nodeFound // beginDefinition;

nodeFound[ s_Association, node_Association ] := If[ currentQ @ s, startInstall[ s, node ] ];

nodeFound[ s_Association, None ] := setupSet[ s, <| "State" -> "NeedsNode" |> ];

nodeFound // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpConfirmNodeInstall*)

(* The user agreed to download Node.js (state "NeedsNode"): SHASUMS256.txt of the latest Node.js 24, then this system's
   archive, into a staging folder of the attempt (<root>/Node/.download-<token>; two setups may download at once) *)
acpConfirmNodeInstall // beginDefinition;

acpConfirmNodeInstall[ id_String ] := Module[ { record, s, platform, staging },
    record = acpAgentSetupState @ id;
    If[ record[ "State" ] =!= "NeedsNode", Return[ record, Module ] ];
    s = <| "Agent" -> id, "Token" -> record[ "Token" ], "Spec" -> record[ "Spec" ] |>;
    platform = nodeArchivePlatform @ $SystemID;
    If[ platform === None, Return[ setupFailed[ s, "NoArchive", <| "system" -> $SystemID |>, None ], Module ] ];
    removeStaleStaging[ ];
    staging = FileNameJoin @ { nodeRoot[ ], ".download-" <> s[ "Token" ] };
    If[ ! ensureDirectory @ staging, Return[ setupFailed[ s, "Extract", <| "folder" -> nodeRoot[ ] |>, None ], Module ] ];
    s = <| s, "Platform" -> platform, "Staging" -> staging |>;
    setupSet[ s, <| "State" -> "DownloadingNode", "Phase" -> "Checksums", "Progress" -> None |> ];
    startDownload[ s, $nodeChecksumsURL, FileNameJoin @ { staging, "SHASUMS256.txt" }, False, checksumsDownloaded ];
    acpAgentSetupState @ id
];

acpConfirmNodeInstall // endDefinition;


checksumsDownloaded // beginDefinition;

checksumsDownloaded[ s_Association, status_Association ] := Module[ { info, archive },
    If[ ! downloadOKQ @ status, Return[ setupFailed[ s, "Download", <| |>, downloadDetail[ $nodeChecksumsURL, status ] ], Module ] ];
    info = parseNodeChecksums[ Replace[ Quiet @ ReadString @ status[ "File" ], Except[ _String ] -> "" ], s[ "Platform" ] ];
    If[ ! AssociationQ @ info, Return[ setupFailed[ s, "NoArchive", <| "system" -> $SystemID |>, None ], Module ] ];
    archive = FileNameJoin @ { s[ "Staging" ], info[ "Name" ] };
    setupSet[ s, <| "Phase" -> "Archive", "Progress" -> 0 |> ];
    startDownload[ <| s, "Archive" -> archive, "Info" -> info |>, info[ "URL" ], archive, True, archiveDownloaded ]
];

checksumsDownloaded // endDefinition;


(* The archive is checked before anything of it is used. FileHash blocks the kernel for about a second (see the top of
   this file). *)
archiveDownloaded // beginDefinition;

archiveDownloaded[ s_Association, status_Association ] := Module[ { hash },
    If[ ! downloadOKQ @ status, Return[ setupFailed[ s, "Download", <| |>, downloadDetail[ s[ "Info", "URL" ], status ] ], Module ] ];
    hash = ToLowerCase @ Replace[ Quiet @ FileHash[ s[ "Archive" ], "SHA256", All, "HexString" ], Except[ _String ] -> "" ];
    If[ hash =!= s[ "Info", "SHA256" ],
        Return[ setupFailed[ s, "Checksum", <| |>, s[ "Info", "Name" ] <> ": expected " <> s[ "Info", "SHA256" ] <> ", got " <> hash ], Module ]
    ];
    extractNode @ s
];

archiveDownloaded // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Extraction*)

(* tar extracts the archive (Windows' own bsdtar reads zip files) into <root>/Node/.extract-<token>, in the runner:
   ExtractArchive would block the kernel for seconds (and failed on npm's long paths here) and drops the executable bit
   of bin/node *)
extractNode // beginDefinition;

extractNode[ s_Association ] := Module[ { dir, tar },
    dir = FileNameJoin @ { nodeRoot[ ], ".extract-" <> s[ "Token" ] };
    deleteDirectory @ dir;
    tar = tarProgram[ ];
    Which[
        ! StringQ @ tar,
            setupFailed[ s, "Extract", <| "folder" -> nodeRoot[ ] |>, "tar was not found." ],
        ! ensureDirectory @ dir,
            setupFailed[ s, "Extract", <| "folder" -> nodeRoot[ ] |>, None ],
        True,
            setupSet[ s, <| "Phase" -> "Extracting", "Progress" -> None, "Task" -> None |> ];
            acpSetCurrentRequest[ requestKey @ s, s[ "Token" ] ];
            acpProcessRun[
                { tar, "-xf", s[ "Archive" ], "-C", dir },
                dir,
                nodeExtracted[ <| s, "Extracted" -> dir |>, # ] &,
                <| "Timeout" -> $extractTimeout, "Request" -> { requestKey @ s, s[ "Token" ] } |>
            ]
    ]
];

extractNode // endDefinition;


(* Windows: System32's tar (a tar from Git or MSYS on PATH can't read zip files) *)
tarProgram // beginDefinition;

tarProgram[ ] := If[ $OperatingSystem === "Windows",
    With[ { tar = FileNameJoin @ { Replace[ Environment[ "SystemRoot" ], Except[ _String ] -> "C:\\Windows" ], "System32", "tar.exe" } },
        If[ FileExistsQ @ tar, tar, None ]
    ],
    acpFindProgram[ "tar" ]
];

tarProgram // endDefinition;


(* The extracted folder (node-v24.24.0-win-x64) is moved into <root>/Node, replacing an incomplete one; one that is
   complete (another setup's) is kept *)
nodeExtracted // beginDefinition;

nodeExtracted[ s_Association, result_Association ] := Module[ { folder, extracted, target, node },
    If[ ! currentQ @ s, Return[ Null, Module ] ];
    If[ result[ "ExitCode" ] =!= 0,
        Return[ setupFailed[ s, "Extract", <| "folder" -> nodeRoot[ ] |>, processDetail @ result ], Module ]
    ];
    folder    = StringDelete[ s[ "Info", "Name" ], (".zip" | ".tar.gz") ~~ EndOfString ];
    extracted = FileNameJoin @ { s[ "Extracted" ], folder };
    target    = FileNameJoin @ { nodeRoot[ ], folder };
    If[ ! AssociationQ @ managedNodeFolder[ target, $OperatingSystem ],
        deleteDirectory @ target;
        Quiet @ RenameDirectory[ extracted, target ]
    ];
    removeStaging @ s;
    node = managedNodeFolder[ target, $OperatingSystem ];
    If[ AssociationQ @ node,
        startInstall[ s, node ],
        setupFailed[ s, "Extract", <| "folder" -> nodeRoot[ ] |>, "node or npm-cli.js is missing in " <> target <> "." ]
    ]
];

nodeExtracted // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Installation*)
startInstall // beginDefinition;

startInstall[ s_Association, node_Association ] := With[ { dir = adapterDirectory @ s[ "Agent" ] },
    If[ ! ensureDirectory @ dir,
        setupFailed[ s, "Install", <| |>, "The folder " <> dir <> " could not be created." ],
        setupSet[ s, <| "State" -> "Installing", "Phase" -> None, "Progress" -> None, "Node" -> node |> ];
        acpLog[ "AgentSetupInstall", <| "Agent" -> s[ "Agent" ], "Node" -> node[ "Node" ], "Version" -> node[ "Version" ] |> ];
        acpSetCurrentRequest[ requestKey @ s, s[ "Token" ] ];
        acpProcessRun[
            npmInstallCommand[ node, dir, s[ "Spec", "Package" ] ],
            dir,
            installFinished[ <| s, "Node" -> node, "Directory" -> dir |>, # ] &,
            <|
                "Timeout"     -> $installTimeout,
                "MaxOutput"   -> $installMaxOutput,
                "ErrorKeep"   -> $installErrorKept,
                "Request"     -> { requestKey @ s, s[ "Token" ] },
                "Environment" -> nodeEnvironment @ node
            |>
        ]
    ]
];

startInstall // endDefinition;


installFinished // beginDefinition;

installFinished[ s_Association, result_Association ] := Module[ { entry, command, saved },
    If[ ! currentQ @ s || TrueQ @ result[ "Cancelled" ], Return[ Null, Module ] ];
    removeNpmCache @ s;
    Which[
        TrueQ @ result[ "StartFailed" ],
            Return[ setupFailed[ s, "NodeStart", <| "path" -> s[ "Node", "Node" ] |>, None ], Module ],
        TrueQ @ result[ "TimedOut" ],
            Return[ setupFailed[ s, "InstallTimeout", <| "minutes" -> Round[ $installTimeout / 60 ] |>, processDetail @ result ], Module ],
        result[ "ExitCode" ] =!= 0,
            Return[ setupFailed[ s, "Install", <| |>, processDetail @ result ], Module ]
    ];
    entry = adapterEntry[ s[ "Directory" ], s[ "Spec" ] ];
    If[ ! StringQ @ entry, Return[ setupFailed[ s, "NoEntry", <| "folder" -> s[ "Directory" ] |>, processDetail @ result ], Module ] ];
    command = { s[ "Node", "Node" ], entry };
    (* The command replaces an earlier one; the user's "Environment" for the agent is kept *)
    saved = acpSetAgentConfigEntry[
        s[ "Agent" ],
        <| Replace[ acpAgentConfigEntry @ s[ "Agent" ], Except[ _Association ] -> <| |> ], "Command" -> command |>
    ];
    If[ FailureQ @ saved, Return[ setupFailed[ s, "Config", <| |>, ToString[ saved, InputForm ] ], Module ] ];
    acpAgentsChanged[ ];
    setupSet[ s, <| "State" -> "Done", "Command" -> command |> ];
    acpLog[ "AgentSetupDone", <| "Agent" -> s[ "Agent" ], "Command" -> command, "Seconds" -> result[ "Duration" ] |> ]
];

installFinished // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*setupFailed*)
setupFailed // beginDefinition;

setupFailed[ s_Association, code_String, params_Association, detail_ ] := (
    If[ currentQ @ s,
        setupSet[ s, <|
            "State"           -> "Failed",
            "Error"           -> code,
            "ErrorParameters" -> params,
            "Detail"          -> detail,
            "Task"            -> None
        |> ];
        acpLog[ "AgentSetupFailed", <| "Agent" -> s[ "Agent" ], "Error" -> code, "Detail" -> detail |> ];
        removeStaging @ s
    ];
    acpAgentSetupState @ s[ "Agent" ]
);

setupFailed // endDefinition;


(* The end of a process's output (standard error first), for the failure's details *)
processDetail // beginDefinition;

processDetail[ result_Association ] := Replace[
    StringTrim @ StringRiffle[ Select[ Lookup[ result, { "Error", "Output" }, "" ], StringQ ], "\n" ],
    {
        "" -> None,
        text_String :> If[ StringLength @ text > $detailLength, "\[Ellipsis]" <> StringTake[ text, -$detailLength ], text ]
    }
];

processDetail // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpCancelAgentSetup*)

(* Cancels a running setup: the download task is removed, a running process (tar, npm) is killed at its next poll, and
   the steps of the attempt that are still on their way do nothing (the record's token is gone). An npm install that
   is cut off leaves an incomplete prefix, which the next install completes. *)
acpCancelAgentSetup // beginDefinition;

acpCancelAgentSetup[ id_String ] := Module[ { record },
    record = acpAgentSetupState @ id;
    If[ ! MatchQ[ record[ "State" ], $$runningState ], Return[ record, Module ] ];
    If[ MatchQ[ record[ "Task" ], _TaskObject ], Quiet @ TaskRemove @ record[ "Task" ] ];
    acpSetCurrentRequest[ requestKey @ <| "Agent" -> id |>, None ];
    setupUpdate[ id, <| #, "State" -> "Cancelled", "Token" -> None, "Task" -> None |> & ];
    removeStaging @ <| "Agent" -> id, "Token" -> record[ "Token" ] |>;
    acpLog[ "AgentSetupCancelled", <| "Agent" -> id, "State" -> record[ "State" ] |> ];
    acpAgentSetupState @ id
];

acpCancelAgentSetup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Staging folders*)

(* The attempt's download and extraction folders. A tar that is killed at its next poll may still hold files; what is
   left is removed by removeStaleStaging. *)
removeStaging // beginDefinition;

removeStaging[ KeyValuePattern[ "Token" -> token_String ] ] :=
    Scan[ deleteDirectory @ FileNameJoin @ { nodeRoot[ ], # <> token } &, { ".download-", ".extract-" } ];

removeStaging[ _ ] := Null;

removeStaging // endDefinition;


(* Staging folders of earlier attempts (a kernel that quit during a download), unless a download runs *)
removeStaleStaging // beginDefinition;

removeStaleStaging[ ] := If[ ! MemberQ[ Values @ $setups, KeyValuePattern[ "State" -> "DownloadingNode" ] ] && DirectoryQ @ nodeRoot[ ],
    Scan[ deleteDirectory, FileNames[ { ".download-*", ".extract-*" }, nodeRoot[ ] ] ]
];

removeStaleStaging // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Downloads*)

(* Downloads url to file; next[s, status] continues in the pump (status: "StatusCode", "File", ...). With progress, the
   attempt's "Progress" follows the download. *)
startDownload // beginDefinition;

startDownload[ s_Association, url_String, file_String, progress_, next_ ] := Module[ { task },
    task = Quiet @ submitDownload[
        url,
        file,
        If[ TrueQ @ progress, Function[ data, acpIsolated @ downloadProgress[ s, data ] ], None ],
        Function[ status, acpIsolated @ If[ currentQ @ s, acpSchedule @ If[ currentQ @ s, next[ s, status ] ] ] ]
    ];
    If[ MatchQ[ task, _TaskObject ],
        setupSet[ s, <| "Task" -> task |> ],
        setupFailed[ s, "Download", <| |>, url <> ": " <> ToString[ task, InputForm ] ]
    ]
];

startDownload // endDefinition;


(* A separate function so that tests can replace it *)
submitDownload // beginDefinition;

submitDownload[ url_String, file_String, progress_, finished_ ] := URLDownloadSubmit[
    url,
    file,
    HandlerFunctions     -> DeleteCases[ <| "TaskProgress" -> progress, "TaskFinished" -> finished |>, None ],
    HandlerFunctionsKeys -> { "StatusCode", "File", "ByteCountDownloaded", "ByteCountTotal" },
    TimeConstraint       -> $downloadTimeConstraint
];

submitDownload // endDefinition;


(* Progress handler (an interrupt): notes whole percents only *)
downloadProgress // beginDefinition;

downloadProgress[ s_Association, data_Association ] := With[
    { done = data[ "ByteCountDownloaded" ], total = data[ "ByteCountTotal" ] },
    If[ NumberQ @ done && NumberQ @ total && total > 0 && currentQ @ s,
        With[ { fraction = Clip[ Floor[ 100 * done / total ] / 100., { 0, 1 } ] },
            If[ acpAgentSetupState[ s[ "Agent" ] ][ "Progress" ] =!= fraction, setupSet[ s, <| "Progress" -> fraction |> ] ]
        ]
    ]
];

downloadProgress[ _, _ ] := Null;

downloadProgress // endDefinition;


downloadOKQ // beginDefinition;
downloadOKQ[ status_Association ] := status[ "StatusCode" ] === 200 && StringQ @ status[ "File" ] && FileExistsQ @ status[ "File" ];
downloadOKQ // endDefinition;


downloadDetail // beginDefinition;
downloadDetail[ url_String, status_Association ] := url <> ": " <> Replace[ status[ "StatusCode" ], { code_Integer :> "HTTP status " <> ToString @ code, _ -> "no response" } ];
downloadDetail // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpAgentSetupStatusText*)

(* The message of an agent's setup state (a string; None for "Idle"), for views: acpLabel may ask the front end, so
   this is not for handlers *)
acpAgentSetupStatusText // beginDefinition;

acpAgentSetupStatusText[ id_String ] := With[ { record = acpAgentSetupState @ id, agent = <| "agent" -> agentName @ id |> },
    Switch[ record[ "State" ],
        "CheckingNode"   , acpLabel[ "AgentSetupCheckingNode" ],
        "NeedsNode"      , acpLabel[ "AgentSetupNeedsNode" ],
        "DownloadingNode", downloadingText @ record,
        "Installing"     , acpLabel[ "AgentSetupInstalling", agent ],
        "Done"           , acpLabel[ "AgentSetupDone", agent ],
        "Failed"         , acpLabel[ "AgentSetupError" <> record[ "Error" ], <| agent, Lookup[ record, "ErrorParameters", <| |> ] |> ],
        "Cancelled"      , acpLabel[ "AgentSetupCancelled" ],
        _                , None
    ]
];

acpAgentSetupStatusText // endDefinition;


downloadingText // beginDefinition;

downloadingText[ record_Association ] := Which[
    record[ "Phase" ] === "Extracting",
        acpLabel[ "AgentSetupExtractingNode" ],
    record[ "Phase" ] === "Archive" && NumberQ @ record[ "Progress" ],
        acpLabel[ "AgentSetupDownloadingNodePercent", <| "percent" -> Round[ 100 * record[ "Progress" ] ] |> ],
    True,
        acpLabel[ "AgentSetupDownloadingNode" ]
];

downloadingText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
