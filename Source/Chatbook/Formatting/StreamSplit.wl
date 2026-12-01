(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming Split*)

(* While a response streams, the parts of it that are finished are written as static content, and they're never
   formatted again (see writeChunk0 in SendChat.wl). A part can only be written once formatting it on its own gives the
   same result as formatting it in the whole response.

   A line-based lexer reads each completed line once, and proposes a split point at the start of a line: after a line
   that closes a code fence, think tag, tool call (its result) or image, and before a tool call opens. It tracks whether
   it's in a code fence, think tag or tool call, so it doesn't propose splits in their contents.

   The formatter decides whether a proposal is used: the uncommitted text is split once with the rules of
   $textDataFormatRules (see $streamSplitSpanRules), and the split point must not cut one of the formatted parts. The
   proposal waits until text after it has arrived, since a part that's still open matches up to the end of the text.

   Known exceptions, which seem unlikely in practice: a part that only matches once text after the split point arrives
   and starts before it (e.g. a multi-line \(...\), ``...`` or image whose closer comes later), and text whose markdown
   escapes or HTML entities change its parts (the split rules see the text before they're replaced). A /retry after a
   tool call that was already written doesn't discard it. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*streamingSplit*)

(* Gives { static, rest, state }: the text that can be written as static content (or None) and the text after it,
   along with the lexer state for the next call. Any change to the text other than an append makes the lexer start
   over. *)
streamingSplit // beginDefinition;

streamingSplit[ content_String, state0_ ] := Module[ { state, split },
    state = scanLines[ content, validSplitState[ content, state0 ] ];
    split = state[ "Split" ];
    Which[
        (* Nothing to propose, or no text after the split point yet. A code fence line can still open a code block,
           which needs text after it: *)
        ! IntegerQ @ split || StringFreeQ[ StringDrop[ content, Min[ split - 1, StringLength @ content ] ], Except[ WhitespaceCharacter ] ],
            { None, content, state },
        split > 1 && streamSplitPointQ[ content, split ],
            { StringTake[ content, split - 1 ], StringDrop[ content, split - 1 ], None },
        True,
            { None, content, <| state, "Split" -> None |> }
    ]
];

streamingSplit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*validSplitState*)

(* The state is used if the lines it has read ("Read") are unchanged: *)
validSplitState // beginDefinition;

validSplitState[ content_String, state: KeyValuePattern[ "Read" -> read_String ] ] /; StringStartsQ[ content, read ] :=
    state;

validSplitState[ _, _ ] :=
    <| "Read" -> "", "Line" -> 1, "Mode" -> "Text", "FenceLine" -> 1, "Split" -> None |>;

validSplitState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*scanLines*)

(* Reads the lines that were completed since the last call: *)
scanLines // beginDefinition;

scanLines[ content_String, state0_Association ] := Module[ { state = state0, start = state0[ "Line" ] },
    Scan[
        Function[
            end,
            state = scanLine[ state, StringTake[ content, { start, end - 1 } ], start, end + 1 ];
            start = end + 1
        ],
        start - 1 + StringPosition[ StringDrop[ content, start - 1 ], "\n" ][[ All, 1 ]]
    ];
    If[ start === state0[ "Line" ], state, <| state, "Read" -> StringTake[ content, start - 1 ], "Line" -> start |> ]
];

scanLines // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*scanLine*)

(* Updates the state for a completed line that starts at `start`. The next line starts at `next`. A split point after a
   code fence, think tag or image is before the newline at the end of its line, so the text after it starts with the
   newline, as it does in the whole response. A tool call takes the newline (see writePendingToolCallInPlace). The
   markers are matched without case, as $textDataFormatRules does, except for ENDRESULT (see $$toolCallEnd): *)
scanLine // beginDefinition;

scanLine[ state_, line_String, start_, next_ ] :=
    scanLine[ state, state[ "Mode" ], line, start, next ];

scanLine[ state_, "Text", line_, start_, next_ ] := Which[
    toolCallLineQ @ line,
        <| state, "Mode" -> "Tool", "Split" -> start |>,
    StringContainsQ[ line, "<think", IgnoreCase -> True ],
        If[ StringContainsQ[ line, "<think" ~~ ___ ~~ "</think", IgnoreCase -> True ],
            <| state, "Split" -> next - 1 |>,
            <| state, "Mode" -> "Think" |>
        ],
    StringContainsQ[ line, "```" ],
        <| state, "Mode" -> "Fence", "FenceLine" -> start |>,
    StringContainsQ[ line, "ENDRESULT" ],
        <| state, "Split" -> next |>,
    (* A table or block quote can continue in the next lines: *)
    StringContainsQ[ line, "![" ~~ ___ ~~ "](" ~~ ___ ~~ ")" ] && ! StringStartsQ[ line, " "... ~~ ("|"|">") ],
        <| state, "Split" -> next - 1 |>,
    True,
        state
];

(* A tool call can be written in a code fence, which is part of the tool call: *)
scanLine[ state_, "Fence", line_, _, next_ ] := Which[
    toolCallLineQ @ line,
        <| state, "Mode" -> "Tool", "Split" -> state[ "FenceLine" ] |>,
    StringContainsQ[ line, "```" ],
        <| state, "Mode" -> "Text", "Split" -> next - 1 |>,
    True,
        state
];

scanLine[ state_, "Think", line_, _, next_ ] :=
    If[ StringContainsQ[ line, "</think", IgnoreCase -> True ], <| state, "Mode" -> "Text", "Split" -> next - 1 |>, state ];

scanLine[ state_, "Tool", line_, _, next_ ] :=
    If[ StringContainsQ[ line, "ENDRESULT" ], <| state, "Mode" -> "Text", "Split" -> next |>, state ];

scanLine // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallLineQ*)

(* Whether a line opens a tool call (see $toolCallFormatRules): *)
toolCallLineQ // beginDefinition;

toolCallLineQ[ line_String ] := Or[
    StringContainsQ[ line, "TOOLCALL:", IgnoreCase -> True ],
    MatchQ[
        StringCases[ line, StartOfString ~~ WhitespaceCharacter... ~~ "/" ~~ cmd: $$cmd ~~ " "... ~~ EndOfString :> cmd, 1 ],
        { _String? toolShortNameQ }
    ]
];

toolCallLineQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*streamSplitPointQ*)

(* Whether the text can be split before position `p` without cutting a formatted part. A part may start with the
   newlines before it (bullets, headings and tables take them). A table or block quote just before the split point
   could still continue in the next line: *)
streamSplitPointQ // beginDefinition;

streamSplitPointQ[ content_String, p_Integer ] := Catch @ Module[ { pos = 1, last = None, len },
    Scan[
        Function[
            part,
            len = StringLength @ partText @ part;
            If[ pos + len > p,
                Throw @ And[
                    Or[
                        StringQ @ part,
                        pos === p,
                        StringMatchQ[ StringTake[ partText @ part, p - pos ], "\n".. ]
                    ],
                    ! openEndedBeforeQ[ content, last, p ]
                ]
            ];
            If[ ! StringQ @ part, last = { part, pos + len - 1 } ];
            pos += len
        ],
        Quiet[
            StringSplit[ content, $streamSplitSpanRules, IgnoreCase -> True ],
            RegularExpression::maxrec
        ]
    ];
    False
];

streamSplitPointQ // endDefinition;

partText // beginDefinition;
partText[ text_String ] := text;
partText[ streamSplitSpan[ _, text_String ] ] := text;
partText // endDefinition;

openEndedBeforeQ // beginDefinition;
openEndedBeforeQ[ content_, { streamSplitSpan[ i_, _ ], end_Integer }, p_ ] :=
    MemberQ[ $streamSplitOpenEnded, i ] && StringMatchQ[ StringTake[ content, { end + 1, p - 1 } ], WhitespaceCharacter... ];
openEndedBeforeQ[ _, _, _ ] := False;
openEndedBeforeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$streamSplitSpanRules*)

(* The rules of $textDataFormatRules, with each one giving the text it matched and its position in the list: *)
streamSplitSpanRule // beginDefinition;

streamSplitSpanRule[ RuleDelayed[ Verbatim[ Condition ][ lhs_, test_ ], _ ], i_Integer ] :=
    RuleDelayed[ Condition[ streamSplitMatch: lhs, test ], streamSplitSpan[ i, streamSplitMatch ] ];

streamSplitSpanRule[ RuleDelayed[ lhs_, _ ], i_Integer ] :=
    RuleDelayed[ streamSplitMatch: lhs, streamSplitSpan[ i, streamSplitMatch ] ];

streamSplitSpanRule // endDefinition;

$streamSplitSpanRules = MapIndexed[ streamSplitSpanRule[ #1, First @ #2 ] &, $textDataFormatRules ];

(* Tables and block quotes match as many lines as possible: *)
$streamSplitOpenEnded = Flatten @ Position[
    $textDataFormatRules,
    HoldPattern @ RuleDelayed[ _, (tableCell|blockQuoteCell)[ _Symbol ] ],
    { 1 },
    Heads -> False
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
