(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ChatData`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* The chat data of a chat output cell has the settings and messages of its request, and the response (see
   makeCompactChatData in SendChat.wl). "Copy ChatObject" and the feedback dialog need it.

   It includes the whole conversation up to the response, so a notebook would grow quickly if each cell stored its own
   (#2138). It's kept in memory instead, and the cell's tagging rules only have its ID ("ChatDataID"). It's no longer
   available after restarting the kernel, or when it was dropped to make room for newer data. Nothing else depends on
   it: chat history is always made from the cells. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$maxChatDataRecords = 100;
$chatDataRecords    = <| |>; (* serialized, since that takes much less memory, with the most recently used last *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*storeChatData*)
(* Gives the ID for the output cell's tagging rules: *)
storeChatData // beginDefinition;
storeChatData[ data_Association ] := setChatDataRecord[ createUUID[ ], BinarySerialize[ data, PerformanceGoal -> "Size" ] ];
storeChatData[ Inherited ] := Inherited;
storeChatData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*setChatDataRecord*)
setChatDataRecord // beginDefinition;

setChatDataRecord[ id_String, bytes_ByteArray ] := (
    KeyDropFrom[ $chatDataRecords, id ];
    $chatDataRecords[ id ] = bytes;
    If[ Length @ $chatDataRecords > $maxChatDataRecords, $chatDataRecords = Rest @ $chatDataRecords ];
    id
);

setChatDataRecord // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*chatDataQ*)
chatDataQ // beginDefinition;
chatDataQ[ cell_CellObject ] := chatDataQ[ cell, CurrentValue[ cell, { TaggingRules, "ChatDataID" } ] ];
chatDataQ[ cell_CellObject, id_String ] := KeyExistsQ[ $chatDataRecords, id ];
(* Cells written by earlier versions have the data itself: *)
chatDataQ[ cell_CellObject, _ ] := StringQ @ CurrentValue[ cell, { TaggingRules, "ChatData" } ];
(* The feedback buttons check this asynchronously, so their cell might have been deleted: *)
chatDataQ[ $Failed ] := False;
chatDataQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*getChatData*)
(* If the data is no longer available, the user gets a message about that instead: *)
getChatData // beginDefinition;

getChatData[ cell_CellObject ] := getChatData[ cell, CurrentValue[ cell, { TaggingRules, "ChatDataID" } ] ];

getChatData[ cell_CellObject, id_String ] :=
    With[ { bytes = Lookup[ $chatDataRecords, id, throwMessageDialog[ "ChatObjectNotAvailable" ] ] },
        setChatDataRecord[ id, bytes ];
        BinaryDeserialize @ bytes
    ];

getChatData[ cell_CellObject, _ ] := Replace[
    CurrentValue[ cell, { TaggingRules, "ChatData" } ],
    {
        encoded_String :> BinaryDeserialize @ BaseDecode @ encoded,
        _ :> throwMessageDialog[ "ChatObjectNotAvailable" ]
    }
];

getChatData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
