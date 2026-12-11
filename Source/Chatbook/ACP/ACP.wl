(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Load Subcontexts*)
$subcontexts = {
    "Wolfram`Chatbook`ACP`Common`",
    "Wolfram`Chatbook`ACP`State`",
    "Wolfram`Chatbook`ACP`Transcript`",
    "Wolfram`Chatbook`ACP`Rendering`",
    "Wolfram`Chatbook`ACP`Agents`",
    "Wolfram`Chatbook`ACP`AgentConfig`",
    "Wolfram`Chatbook`ACP`AgentIcons`",
    "Wolfram`Chatbook`ACP`SSH`",
    "Wolfram`Chatbook`ACP`Connection`",
    "Wolfram`Chatbook`ACP`Git`",
    "Wolfram`Chatbook`ACP`AgentSetup`",
    "Wolfram`Chatbook`ACP`Remote`",
    "Wolfram`Chatbook`ACP`Review`",
    "Wolfram`Chatbook`ACP`PermissionDetails`",
    "Wolfram`Chatbook`ACP`Sessions`",
    "Wolfram`Chatbook`ACP`FolderPicker`",
    "Wolfram`Chatbook`ACP`AgentsWindow`",
    "Wolfram`Chatbook`ACP`MCP`",
    "Wolfram`Chatbook`ACP`Attachments`",
    "Wolfram`Chatbook`ACP`PromptNotebook`",
    "Wolfram`Chatbook`ACP`UI`"
};

Scan[ Needs[ # -> None ] &, $subcontexts ];

$ChatbookContexts = Union[ $ChatbookContexts, $subcontexts ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
