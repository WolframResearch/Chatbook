(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Serialization`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ErrorUtils`" ];

(* Reads text in the cell syntax of docs/cell-syntax.md, which CellToString writes with "IncludeXML" and
   "PreserveBoxes" (cellsFromString). Nothing is written to a notebook, and no code of the text is run, except for the
   <MakeBoxes> and <ToBoxes> tags, which are given to the kernel of the evaluator tool, and for data (<RawBoxes>,
   options) when that kernel is the user's session, where data is evaluated without being checked (sessionEvaluatorQ).
   Serialization.wl loads this file after ExactBodies.wl, the reader of the bodies. The two share its private context,
   so the writer uses what the reader defines. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)

(* Seconds that the evaluation of one <MakeBoxes> or <ToBoxes> tag may take *)
$cellTagSeconds = 30;

(* Characters of the model's text that a message repeats *)
$maxQuotedLength = 80;

(* Styles of cells that hold boxes, so that a body of one piece that is not text gives BoxData (see textContent).
   UsageInputs cells of resource definition notebooks hold a function's usage template. *)
$boxContentStyles = { "DisplayFormula", "DisplayFormulaNumbered", "Picture", "UsageInputs" };

(* The content of an example delimiter in documentation and resource definition notebooks (see cellContent). Its
   interpretation, which starts the input line numbers of the next example again from 1, is held, as in the cell that a
   definition notebook's Delimiter button writes. *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
$exampleDelimiterContent = BoxData @ InterpretationBox[ Cell[ "\t", "ExampleDelimiter" ], $Line = 0; Null ];
(* :!CodeAnalysis::EndBlock:: *)

(* A symbol that the kernel reads from <RawBoxes> or options and that the scan before it did not see is made in this
   context, where it is refused, and not in a context of the user *)
$dataContext = "Wolfram`Chatbook`CellSyntax`Data`";

(* The state of a call. These variables only have values inside of the Block that sets them.
   Set by cellsFromString, for the whole text:
     $cells               "Cells": the existing cell of an id, as an association or a function
     $originals           "Originals": what CellToString recorded, <| id -> <| text -> boxes |> |>
     $sharedOriginals     the records of all cells as one (see sharedOriginals), made when they are first asked for
     $extraAttributes     "ExtraAttributes": the names of the attributes of the caller's own
     $tagCount            the number of cell tags that were read so far
   Set by blockCells, for one cell tag:
     $cellID              the id of the cell that is being written, whose own originals are looked up first
     $cellName            what a message calls the cell that it is about (it has a value outside of a tag too)
   Set by tagCell, while the content of a cell is made:
     $existingCell        the cell that the tag names, whose own templates a body can hold (None for a new cell)
   Set by codeContent and codeBoxes, while the code of a cell is written:
     $spaced              True if the spaces around operators are CellToString's, which are taken out
     $lineBreak           the line break that the cell uses
     $operatorCharacters  ASCII form -> character, for the operators that the cell only has as characters
   A refusal is thrown to $refused, which cellsFromString and evaluateToBoxes catch. *)
$cellName = "The text";

$tagAttributes = "((?:\\s+[A-Za-z]+=(?:'[^']*'|\"[^\"]*\"))*)";

$$selectionMarker = "<selection>" | "</selection>";

(* A string or a comment of code, in which nothing is a tag. Comments nest, as they do in Wolfram Language, and a quote
   in a comment starts no string: "(* a (* b *) 12\" *)" is one comment. A comment is read as the front end tokenizes
   it, since the front end tokenizes the code: a backslash takes a backslash or a "(" after it, so \( followed by a
   star opens no comment (the kernel would nest there). Neither goes on past a line that starts with a cell tag or with
   </cell, which no body has (see $$cellTagLine): a quote or the start of a comment without its end there starts
   nothing, e.g. a lone quote in text or one that a cut left in a truncated body. *)
$innerLineBreak = "\\n(?!(?i)</?cell[\\s>/])";

$codeString = "\"(?:[^\"\\\\\\n]++|\\\\[\\s\\S]|" <> $innerLineBreak <> ")*+\"";

$codeComment = StringJoin[
    "(?<comment>\\(\\*(?:[^(*\\\\\\n]++|\\\\[\\\\(]?|\\((?!\\*)|\\*(?!\\))|", $innerLineBreak, "|(?&comment))*+\\*\\))"
];

$stringOrComment = $codeString <> "|" <> $codeComment;

$$stringOrComment = RegularExpression @ $stringOrComment;

(* The steps of a body up to its </cell> (see $blockRules), which are not taken in another way when what follows them
   does not match. The argument is what a "(" with a star after it starts. *)
bodySteps // beginDefinition;

bodySteps[ commentStart_String ] := StringJoin[
    "(?:(?!\\n?</cell>)(?:(?:[^\"(<\\n\\\\]++|\\((?!\\*)|\\\\(?!\"))++|[<\\n]|\\\\\"|",
    $codeString, "|\"|", commentStart,
    "))*+"
];

bodySteps // endDefinition;

(* What the text is split by. A cell tag is read wherever it starts outside of a body, so tags can follow one another
   on a line.
   - A cell tag without a body, which only changes attributes.
   - A cell tag with a body. The body ends at the first </cell> that is not inside of a string or a comment of code
     (models write XML with </cell> in strings). Every body is read this way; in text a lone quote starts nothing (see
     $innerLineBreak). CellToString writes no </cell> in a body. Each step of the body (see bodySteps) takes a run of
     other characters (a backslash too, unless a quote follows it), a backslash with the quote after it, a string, a
     comment or one character. As in Wolfram Language, a quote after a backslash starts no string: otherwise each quote
     of escaped JSON would start a string that is searched to the end of the body. The line breaks around a body are not
     part of it.
     Many starts of comments without an end are normal in other languages (a star after the "(" of a call in Python).
     If the end of each one was searched for, large bodies would be slow and then not read at all
     (RegularExpression::maxrec, GH#2117). So the first part of the body stops at the first one, and the second part
     reads the rest without comments.
     A body with a quote or a comment that Wolfram Language leaves open (a 12" pipe, a quote in inline code,
     "C:\temp\", f followed by an open comment and args), whose </cell> does not start a line (tags on one line, or
     indented), runs on to the next </cell> outside of a string if a closing quote or the end of a comment follows
     before a line that starts with a cell tag or with </cell. Unless the body is code, it is then refused if it has a
     whole cell tag in it (see requireNoMergedCell). *)
$blockRules = {
    RegularExpression[ "(?i)<cell" <> $tagAttributes <> "\\s*/>" ] :> cellTag[ "$1", None ],
    RegularExpression @ StringJoin[
        "(?i)<cell", $tagAttributes, "\\s*>\\n?",
        "(", bodySteps @ $codeComment, bodySteps[ "\\(" ], ")\\n?</cell>"
    ] :> cellTag[ "$1", "$2" ]
};

(* What the rules above leave between the cell tags: a cell tag that they did not read, and a closing tag *)
$$strayCellTag = RegularExpression[ "(?i)<cell[\\s>/]" ];
$$strayCellEnd = RegularExpression[ "(?i)</cell>" ];

(* A line of a body that starts with a cell tag: the tag of the body was not closed *)
$$cellTagLine = RegularExpression[ "(?mi)^<cell[\\s>/]" ];

(* The end of a cell and the tag of the next one, which has an id or a style, unlike most XML with cell tags *)
$$nextCellTag = RegularExpression[ "(?i)</cell>\\s*<cell" <> $tagAttributes <> "\\s+(?:id|style)=" ];

(* A <RawBoxes> tag as a regular expression, in which "$1" is the text between the tags. A tag holds no other tag, so
   that text with many opening tags is not searched to its end from each of them. *)
$rawBoxesTag = "<RawBoxes>((?:(?!</?RawBoxes>).)*+)</RawBoxes>";

(* Boxes that run code when they are shown *)
$$dynamicHead = Alternatives[
    DynamicBox, DynamicModuleBox, DynamicWrapperBox, ActionMenuBox, Dynamic, DynamicModule, DynamicWrapper,
    EventHandlerTag
];

(* Options that hold code that runs without being asked for, by the name that they are written with as a symbol or as
   a string. InitializationCell is not one of them: models need to set it often, and an initialization cell has a
   background of its own, so the user can see which cells are. *)
$codeOptions = {
    "ButtonFunction", "CellDynamicExpression", "CellEpilog", "CellEvaluationFunction", "CellEventActions",
    "CellProlog", "ComponentwiseContextMenu", "ContextMenu", "Deinitialization", "Initialization",
    "NotebookDynamicExpression", "NotebookEventActions"
};

$$codeOption = (Rule | RuleDelayed)[ _? codeOptionQ, _ ];

(* The heads of plain data: boxes that typeset, and what their arguments and the values of options are made of. This is
   a list and not a test of names, since UnitBox and CoordinateBoundingBox are functions. Graphics are not plain data.
   A TemplateBox is not either: it shows and does what the stylesheet style of its name says, which for some styles
   is to evaluate or to open something on a click. *)
$$dataHead = Alternatives[
    AdjustmentBox, ButtonBox, ErrorBox, FormBox, FractionBox, FrameBox, GridBox, InterpretationBox, ItemBox,
    OverscriptBox, PaneBox, PanelBox, RadicalBox, RotationBox, RowBox, SqrtBox, StyleBox, SubscriptBox,
    SubsuperscriptBox, SuperscriptBox, TagBox, TooltipBox, UnderoverscriptBox, UnderscriptBox,
    List, Rule, RuleDelayed, Association, RGBColor, GrayLevel, Hue, CMYKColor, LightDarkSwitched, Opacity, Directive,
    URL, Cell, BoxData, TextData, Scaled, Offset, DirectedInfinity
];

(* Arithmetic on numbers and Inherited, as in the values of options (1.5*Inherited, 1/2) *)
$$number     = _Integer | _Real | Inherited;
$$arithmetic = (Times | Plus)[ ($$number | Power[ $$number, -1 ]).. ];

(* Boxes of plain data that act when they are evaluated or clicked: a TagBox whose tag is not a string (the kernel
   reads it as a function of the content), and a button that is not just a hyperlink (other styles and options carry
   functions) *)
$$hyperlinkOptions = OrderlessPatternSequence[
    BaseStyle -> "Hyperlink" | "Link",
    ButtonData -> _String | _URL | { _String | _URL, _ },
    (ButtonNote -> _)...
];

$$actingBox = TagBox[ _, Except[ _String ], ___ ] | Except[ ButtonBox[ _, $$hyperlinkOptions ], _ButtonBox ];

(* An operator with limits or an index (an integral, a sum, a partial derivative): a script box whose base is one
   character that is not of a name or a number *)
$$scriptedOperator = Alternatives[
    SubscriptBox, SuperscriptBox, SubsuperscriptBox, UnderscriptBox, OverscriptBox, UnderoverscriptBox
][ _String? operatorCharacterQ, __ ];

(* Stands for the boxes of a tag or a URI while the front end tokenizes the code around them *)
$operand = TagBox[ "", "Operand" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Pieces*)

(* The parts of a body that are not typed text: the tags of the syntax and expression URIs. These are in code and in
   text. The names of tags are read without regard to case. *)
$tagPieceRules := $tagPieceRules = {
    RegularExpression[ "(?si)" <> $rawBoxesTag ] :> rawPiece[ "$1" ],
    RegularExpression[ "(?si)<(MakeBoxes|ToBoxes)([^>]*)>(.*?)</\\1>" ] :> evalPiece[ "$1", "$2", "$3" ],
    uri: ("![" ~~ Except[ "]" | "\n" ]... ~~ "](" ~~ $$attachmentURI ~~ ")") :> uriPiece @ uri,
    uri: ("<!" ~~ $$attachmentURI ~~ "!>") :> uriPiece @ uri,
    $iconizeTagRule
};

(* A tag of the syntax that the rules above did not read, since its other tag is missing *)
$$strayTag = RegularExpression[ "(?i)<(/?)(RawBoxes|MakeBoxes|ToBoxes|Iconize)\\b" ];

(* The pieces of code. A string and a comment are text whatever they hold: no tag, URI or selection marker is read in
   them. A marker of a selection is not content. Models sometimes escape operators as in HTML, which is valid code with
   another meaning (# < 2 &amp;] is a function times a symbol amp), so these are read as the operators (GH#2091). *)
$codePieceRules := $codePieceRules = Flatten @ {
    text: $$stringOrComment :> literal @ text,
    $$selectionMarker :> "",
    "&amp;" :> "&",
    "&lt;"  :> "<",
    "&gt;"  :> ">",
    $tagPieceRules
};

(* The pieces of text. A backslash and the character after it are never the start of a piece, except for math.
   - Math is $$...$$, \(...\) or \[...\] (which is not a long name, \[Alpha]).
   - Asterisks are emphasis only where they are not inside of a word: the marker opens after and closes before
     anything but a letter or a digit, with no space on its inside. So 2*3*4 and 2 * 3 * 4 are text. Asterisks that
     open nothing are text as a whole run, so that no emphasis starts in the middle of them. Underscores are read the
     same way (CellToString escapes the ones at the ends of words).
   - Emphasis ends at its first closing marker, as CellToString writes it: "**a***b*" is two pieces. Bold can also
     hold italic, and italic bold, whose markers can touch the outer ones: "**a *b***".
   - An image link is a link: nothing is fetched.
   - A table is a header row and a row of dashes under it: other pipes are text.
   - A single backtick is not part of the syntax, but models write inline code that way. *)
$textPieceRules := $textPieceRules = Flatten @ {
    RegularExpression[ "(?s)\\\\\\((.+?)\\\\\\)" ] :> markdownPiece[ "Math", "$0", "$1" ],
    RegularExpression[ "(?s)\\\\\\[(?!\\w+\\])(.+?)\\\\\\]" ] :> markdownPiece[ "Math", "$0", "$1" ],
    (* The opener of linear syntax stays in the text, where it is refused: *)
    opener: "\\!\\(" :> opener,
    escape: ("\\" ~~ _) :> escape,
    $tagPieceRules,
    RegularExpression[ "``([^\\n]+?)``" ] :> markdownPiece[ "Code", "$0", "$1" ],
    RegularExpression[ "(?s)\\$\\$(.+?)\\$\\$" ] :> markdownPiece[ "Math", "$0", "$1" ],
    RegularExpression[ "~~(?=\\S)((?:\\\\.|[^\\\\\\n~])+?)(?<=\\S)~~" ] :> markdownPiece[ "Emphasis", "$0", "~~", "$1" ],
    RegularExpression[
        "(?<![A-Za-z0-9])(\\*{1,3})(?=\\S)((?:\\\\.|[^\\\\\\n*])+?)(?<=\\S)\\1(?![A-Za-z0-9])"
    ] :> markdownPiece[ "Emphasis", "$0", "$1", "$2" ],
    RegularExpression[
        "(?<![A-Za-z0-9])\\*\\*(?=\\S)((?:\\\\.|[^\\\\\\n*]|\\*(?=[^\\s*])(?:\\\\.|[^\\\\\\n*])+?(?<=\\S)\\*)+?)(?<=\\S)\\*\\*(?![A-Za-z0-9])"
    ] :> markdownPiece[ "Emphasis", "$0", "**", "$1" ],
    RegularExpression[
        "(?<![A-Za-z0-9])\\*(?=\\S)((?:\\\\.|[^\\\\\\n*]|\\*\\*(?=[^\\s*])(?:\\\\.|[^\\\\\\n*])+?(?<=\\S)\\*\\*)+?)(?<=\\S)\\*(?![A-Za-z0-9])"
    ] :> markdownPiece[ "Emphasis", "$0", "*", "$1" ],
    RegularExpression[ "\\*+" ] :> "$0",
    RegularExpression[
        "(?<!\\w)(_{1,3})(?=\\S)((?:\\\\.|[^\\\\\\n_]|(?<=\\w)_(?=\\w))+?)(?<=\\S)\\1(?!\\w)"
    ] :> markdownPiece[ "Emphasis", "$0", "$1", "$2" ],
    "!" ~~ link: $$markdownLink :> markdownPiece[ "Link", link, link ],
    link: $$markdownLink :> markdownPiece[ "Link", link, link ],
    RegularExpression[
        "\\|[^\\n]*\\n[ \\t]*\\|?(?:[ \\t]*:?-+:?[ \\t]*\\|)*[ \\t]*:?-+:?[ \\t]*\\|?[ \\t]*(?![^\\n])(?:\\n[ \\t]*\\|[^\\n]*)*"
    ] :> markdownPiece[ "Table", "$0", "$0" ],
    RegularExpression[ "`([^`\\n]+)`" ] :> markdownPiece[ "Code", "$0", "$1" ]
};

(* In a structured notebook, inline code with a "!" before it is the code as it is (literalCell). After a letter or a digit
   the "!" is text. *)
$literalCodeRules = {
    RegularExpression[ "(?<!\\w)!``([^\\n]+?)``" ] :> markdownPiece[ "LiteralCode", "$0", "$1" ],
    RegularExpression[ "(?<!\\w)!`([^`\\n]+)`" ] :> markdownPiece[ "LiteralCode", "$0", "$1" ]
};

(* What plain text is read as, from left to right: an escape, a long name, an HTML entity *)
$textEscapes := $textEscapes = {
    "\\" ~~ char: ("\\" | "`" | "$" | "*" | "|" | "]" | "~" | "_" | "#") :> char,
    name: $$longName :> longNameCharacter @ name,
    entity: ("&" ~~ ("#" | "") ~~ WordCharacter.. ~~ ";") :> importHTMLEntities @ entity
};

(* Tokens that CellToString writes a space after, and those that it writes a space before *)
$spaceBefore := $spaceBefore = AssociationThread[ List @@ $$spacedInfixOperator -> True ];
$spaceAfter  := $spaceAfter  = Append[ $spaceBefore, "," -> True ];

(* What a token is compared by: an operator character is its ASCII form, and a line break is a line break *)
$tokenTexts := $tokenTexts = Append[ $operatorASCIIForms, "\[IndentingNewLine]" -> "\n" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*cellsFromString*)
cellsFromString // beginDefinition;
cellsFromString // Options = { "Cells" -> <| |>, "Originals" -> <| |>, "ExtraAttributes" -> { } };

(* Gives a record for each cell tag of the text, in their order, or a Failure with a message for the model:
     <| "ID" -> id | None, "Cell" -> Cell[ ... ] | Missing[ "Unchanged" ],
        "Attributes" -> <| "Styles" -> { ... }, "Options" -> { ... } |>, "Extra" -> <| name -> value, ... |>, "Tag" -> n |>
   - "Cells" gives the existing cell of an id: an association, or a function that gives the Cell or a Missing. For the
     block of a structured notebook it gives the section (an association, see sectionItems), and the "Cell" of its
     record is then the list that sectionItems gives.
   - "Originals" is what CellToString recorded in $cellOriginals.
   - "ExtraAttributes" are the names of attributes of the caller's own, which a cell tag can then have. They are not
     read here: "Extra" has the ones that the tag gives, with their values.
   - "Tag" is the number of the cell tag in the text, which a message names a new cell by. *)
cellsFromString[ text_String, OptionsPattern[ ] ] :=
    catchAlways @ Block[
        {
            $cells           = OptionValue[ "Cells" ],
            $originals       = Replace[ OptionValue[ "Originals" ], Except[ _Association ] -> <| |> ],
            $sharedOriginals = None,
            $extraAttributes = OptionValue[ "ExtraAttributes" ],
            $tagCount        = 0,
            $cellName        = "The text outside of cell tags"
        },
        Catch[
            Join @@ Map[
                blockCells,
                StringSplit[ StringDelete[ StringReplace[ text, "\r\n" | "\r" -> "\n" ], StartOfString ~~ "\:feff" ], $blockRules ]
            ],
            $refused
        ]
    ];

cellsFromString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*refuse*)
refuse // beginDefinition;

(* Ends the call with a message that says what the model has to change. `1` in a template is the cell it is about. *)
refuse[ template_String, parameters___ ] :=
    Throw[
        Failure[ "CellSyntax", <| "MessageTemplate" -> template, "MessageParameters" -> { $cellName, parameters } |> ],
        $refused
    ];

refuse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*quoted*)
quoted // beginDefinition;
quoted[ text_String ] /; StringLength @ text > $maxQuotedLength := StringTake[ text, $maxQuotedLength ] <> "...";
quoted[ text_String ] := text;
quoted // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Blocks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*blockCells*)
blockCells // beginDefinition;

(* Only cell tags are read. Between them there can be blank lines and the markers of a selection. *)
blockCells[ text_String ] := (
    requireNoCellTag @ text;
    If[ ! StringMatchQ[ StringDelete[ text, $$selectionMarker ], WhitespaceCharacter... ],
        refuse[
            "`1` is not read (`2`). Write each new cell as its own <cell style='...'> block: the tag on a line, the \
content on the next lines and </cell> on a line of its own. Blank lines between the blocks are fine.",
            quoted @ StringTrim @ StringDelete[ text, $$selectionMarker ]
        ]
    ];
    { }
);

blockCells[ cellTag[ attributeText_String, body_ ] ] :=
    Module[ { attributes, id },
        attributes = tagAttributes @ attributeText;
        id = Replace[ Lookup[ attributes, "id", None ], written_String :> tagID @ written ];
        $tagCount++;
        Block[
            {
                $cellName = If[ StringQ @ id, "Cell " <> id, "Cell tag " <> ToString @ $tagCount <> " (a new cell)" ],
                $cellID   = id
            },
            If[ StringQ @ body && StringContainsQ[ body, $$cellTagLine ],
                refuse[ "`1` has a line in its body that starts with <cell. Close every cell tag with </cell> before \
the next one starts. A <cell that is content does not start a line: in text it is written &lt;cell, and in code the \
line break before it is written as \\n inside of the string." ]
            ];
            { tagCell[ attributes, body, id ] }
        ]
    ];

blockCells // endDefinition;


(* The id of a cell as CellToString writes it (c3), for the forms that models write it in: C3, #c3, #3 and 3. The
   records of the cell and what is asked of the caller have this id. Any other id is as it is written. *)
tagID // beginDefinition;

tagID[ id_String ] := StringReplace[
    StringTrim @ id,
    StartOfString ~~ ("#" | "") ~~ ("c" | "C" | "") ~~ number: DigitCharacter.. ~~ EndOfString :> "c" <> number
];

tagID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requireNoCellTag*)
requireNoCellTag // beginDefinition;

requireNoCellTag[ text_String ] := Which[
    StringContainsQ[ text, $$strayCellTag ],
        refuse[ "`1` has a cell tag that could not be read. Write <cell name='value' ...>, the body on the next \
lines and </cell> on a line of its own, or <cell name='value' .../> to change only the attributes of a cell." ],
    StringContainsQ[ text, $$strayCellEnd ],
        refuse[ "A </cell> has no cell tag that it closes. The body of a cell ends at its first </cell> that is not \
inside of a string or a comment of code, and a line that starts with </cell> is not inside of one. A </cell> that is \
content is written &lt;/cell> in text, and in code inside of a string or a comment, but not at the start of a line." ]
];

requireNoCellTag // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*tagAttributes*)
tagAttributes // beginDefinition;

tagAttributes[ text_String ] := Association @ StringCases[
    text,
    {
        name: LetterCharacter.. ~~ "='" ~~ value: Except[ "'" ]... ~~ "'" :> name -> importHTMLEntities @ value,
        name: LetterCharacter.. ~~ "=\"" ~~ value: Except[ "\"" ]... ~~ "\"" :> name -> importHTMLEntities @ value
    }
];

tagAttributes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*tagCell*)
tagCell // beginDefinition;

(* The existing cell of an id is asked for once. A tag without a body leaves the content of its cell alone. *)
tagCell[ attributes_Association, body_, id_ ] :=
    Module[ { names, shown, unknown, old, styles, options },
        names   = Join[ { "id", "style", "CellLabel", "CellTags", "options" }, $extraAttributes ];
        (* attributes that only say how a cell was read: *)
        shown   = If[ structuredNotebookQ[ ] && StringQ @ id, { "truncated", "format", "placeholder" }, { "truncated" } ];
        unknown = DeleteCases[ Keys @ attributes, Alternatives @@ Join[ names, shown ] ];
        If[ unknown =!= { },
            refuse[
                "`1` has the attribute `2`, which is not one of `3` and `4`.",
                First @ unknown,
                StringRiffle[ Most @ names, ", " ],
                Last @ names
            ]
        ];
        old = If[ StringQ @ id, $cells @ id, None ];
        If[ AssociationQ @ old, Return[ tagSection[ attributes, body, old ], Module ] ];
        If[ StringQ @ id && ! MatchQ[ old, _Cell ],
            refuse[ "`1` does not exist. Use the id of a cell that was read, or leave the id out to write a new cell." ]
        ];
        If[ KeyExistsQ[ attributes, "truncated" ] && StringQ @ body,
            refuse[ "`1` has the attribute truncated, so its body was cut when it was read and is not the whole cell. \
Read the cell without a length limit and write that, or leave out the attribute if the body is new." ]
        ];
        { styles, options } = stylesAndOptions[ attributes, old ];
        <|
            "ID"         -> id,
            "Cell"       -> If[ body === None && old =!= None,
                                Missing[ "Unchanged" ],
                                Block[ { $existingCell = old },
                                    Cell[
                                        cellContent[ Replace[ body, None -> "" ], old, styles ],
                                        Sequence @@ styles,
                                        Sequence @@ If[ old === None, newCellOptions[ styles, options ], options ]
                                    ]
                                ]
                            ],
            "Attributes" -> <| "Styles" -> styles, "Options" -> options |>,
            "Extra"      -> KeyTake[ attributes, $extraAttributes ],
            "Tag"        -> $tagCount
        |>
    ];

tagCell // endDefinition;


(* The record of the tag of a section (see sectionItems). Its "Cell" is the list of its item cells. *)
tagSection // beginDefinition;

tagSection[ attributes_Association, body_, section_Association ] := <|
    "ID"         -> $cellID,
    "Cell"       -> If[ body === None, Missing[ "Unchanged" ], sectionItems[ section, body ] ],
    "Attributes" -> <| "Styles" -> { }, "Options" -> { } |>,
    "Extra"      -> KeyTake[ attributes, $extraAttributes ],
    "Tag"        -> $tagCount
|>;

tagSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Attributes*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*stylesAndOptions*)
stylesAndOptions // beginDefinition;

(* The styles and options of the cell that a tag stands for. An attribute that is left out, or that says what the tag
   of the existing cell says, changes nothing. Any other value is the model's: it is checked as text of a body is (the
   options as data, see attributeOptions), and replaces what that attribute shows of the cell. An option that the tag
   does not show is kept. *)
stylesAndOptions[ attributes_Association, old_ ] :=
    Module[ { shown, styles, options },
        { shown, styles, options } = Replace[
            old,
            {
                Cell[ _, arguments___ ] :> {
                    cellAttributes @ old,
                    Cases[ { arguments }, _String ],
                    DeleteCases[ Cases[ { arguments }, _Rule | _RuleDelayed ], CellObject -> _ ]
                },
                None :> { <| |>, { }, { } }
            }
        ];
        KeyValueMap[
            Function[ { name, value },
                Which[
                    value === Lookup[ shown, name, "" ], Null,
                    name === "style", requireInert @ value; styles = StringTrim /@ StringSplit[ value, "," ],
                    True, options = replaceOptions[ options, attributeOptions[ name, value, options ], name ]
                ]
            ],
            KeyTake[ attributes, { "style", "CellLabel", "CellTags", "options" } ]
        ];
        { styles, options }
    ];

stylesAndOptions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*attributeOptions*)
attributeOptions // beginDefinition;

attributeOptions[ "CellLabel", "", _ ] := { };
attributeOptions[ "CellLabel", label_String, _ ] := (requireInert @ label; { CellLabel -> label });

(* Tags are trimmed, since models write them with ", " between them, and empty ones are left out.
   Not handled: a tag with white space at an end loses it once the attribute is changed. *)
attributeOptions[ "CellTags", tags_String, _ ] := (
    requireInert @ tags;
    Replace[
        DeleteCases[ StringTrim @ StringSplit[ tags, "," ], "" ],
        { { } :> { }, { tag_ } :> { CellTags -> tag }, list_ :> { CellTags -> list } }
    ]
);

(* An option that is written as the tag of the cell showed it, as a whole item of the list, is the cell's own
   (FontSize -> 12.5 starts with FontSize -> 12, and is a new option). A string stands for it while the others are
   parsed and checked, so that it is neither: they are the model's, and have to pass the rule for its data (see
   checkedData). The options that a tag never shows are not the model's to set.
   Not handled: an option of the cell that is written between two commas inside of the value of another option is also
   taken for an item. Its string is left there in a list, an association or the arguments of a function, and in a
   string it gives a refusal about the symbol Option. *)
attributeOptions[ "options", text_String, old_List ] :=
    Module[ { own, shown, markers, held },
        own     = Select[ old, cellAttributes[ Cell[ "", # ] ][ "options" ] =!= "" & ];
        shown   = $$itemStart ~~ cellAttributes[ Cell[ "", # ] ][ "options" ] ~~ $$itemEnd & /@ own;
        markers = Array[ "Option " <> ToString @ # <> " of the cell" &, Length @ own ];
        held    = heldData[ "{" <> StringReplace[ text, Thread[ shown -> (ToString[ #, InputForm ] & /@ markers) ] ] <> "}", "options", text ];
        If[ ! With[ { marker = Alternatives @@ markers }, MatchQ[ held, HoldComplete @ { ((Rule | RuleDelayed)[ _Symbol, _ ] | marker)... } ] ],
            refuse[ "`1` has options that are not name -> value rules with commas between them: `2`", quoted @ text ]
        ];
        Replace[
            Cases[ held, _[ name: $$hiddenCellOption, _ ] :> name, { 2 } ],
            { name_, ___ } :> refuse[ "`1` has the option `2`, which a cell tag does not show and cannot set. Leave \
it out: the cell keeps its own.", name ]
        ];
        Replace[ checkedData[ held, "options", text ], Thread[ markers -> own ], { 1 } ]
    ];

attributeOptions // endDefinition;

(* The start and the end of an item of a list with commas between items, with the white space around it: *)
$$itemStart = RegularExpression[ "(?<=\\A|,)\\s*" ];
$$itemEnd   = RegularExpression[ "\\s*(?=,|\\z)" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*replaceOptions*)
replaceOptions // beginDefinition;

(* Puts the options that an attribute gives in the place of the ones that it showed, so that an option keeps its
   position. A new option also replaces one of the same name that the attribute did not show. *)
replaceOptions[ options_List, new_List, attribute_String ] := Join[
    Replace[
        options,
        option: _[ name_, _ ] :> FirstCase[
            new,
            _[ name, _ ],
            If[ cellAttributes[ Cell[ "", option ] ][ attribute ] === "", option, Nothing ]
        ],
        { 1 }
    ],
    DeleteCases[ new, _[ Alternatives @@ options[[ All, 1 ]], _ ] ]
];

replaceOptions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Content*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cellContent*)
cellContent // beginDefinition;

(* A delimiter has an empty body whatever its content is *)
cellContent[ "", old: Cell[ content_, ___ ], _ ] /; MatchQ[ old, Cell[ __, $$delimiterStyle, ___ ] ] := content;

(* Another cell, new or given the style, gets the content that documentation and resource definition notebooks give an
   example delimiter, since a model can't be expected to know it *)
cellContent[ "", _, styles_List ] /; MemberQ[ styles, "ExampleDelimiter" ] := $exampleDelimiterContent;

(* A body that is what CellToString writes for the existing cell gives its content back, whatever it holds. Any other
   body of a cell whose style makes it code is checked for a fence, also when the cell holds a string or text. The body
   of any other cell is checked for a cell that was read into it. *)
cellContent[ body_String, old_, styles_List ] :=
    With[ { kind = bodyKind[ old, styles ] },
        If[ MatchQ[ old, _Cell ] && kind === contentKind @ old && StringDelete[ body, $$selectionMarker ] === Block[ { $cellOriginals = None }, exactBody @ old ],
            First @ old,
            If[ styleKind @ styles === "Code", requireNoFence @ body, requireNoMergedCell @ body ];
            Replace[
                kind,
                {
                    "Code"  :> codeContent[ body, old, styles ],
                    "Plain" :> plainContent @ body,
                    "Text"  :> textContent[ body, old, styles ]
                }
            ]
        ]
    ];

cellContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*bodyKind*)
bodyKind // beginDefinition;

(* The kind of a body is that of the content of an existing cell, unless the tag gives the cell a style of another
   kind. The kind of a new cell is that of its style. *)
bodyKind[ old: Cell[ _, arguments___ ], styles_List ] /; styleKind @ styles === styleKind @ Cases[ { arguments }, _String ] :=
    contentKind @ old;

bodyKind[ _, styles_List ] := styleKind @ styles;

bodyKind // endDefinition;


styleKind // beginDefinition;

styleKind[ styles_List ] := Which[
    IntersectingQ[ styles, $codeCellStyles ], "Code",
    IntersectingQ[ styles, { "Program", "ExternalLanguage" } ], "Plain",
    True, "Text"
];

styleKind // endDefinition;


contentKind // beginDefinition;

(* What CellToString writes the content of a cell as. Boxes in a cell of text, and content that is neither text nor
   boxes, are written as a piece of text. *)
contentKind[ cell: Cell[ content_, ___ ] ] := Which[
    ! MatchQ[ cell, Cell[ _String | _BoxData, ___, $$plainStringStyle, ___ ] ], "Text",
    StringQ @ content, "Plain",
    True, "Code"
];

contentKind // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requireNoMergedCell*)
requireNoMergedCell // beginDefinition;

(* A quote or a comment that a body leaves open can take the next cell of the text into the body (see $blockRules), and
   nothing else would report that the cell is not written (GH#2116).
   Not handled: a body of code, where strings hold XML with such tags, and a next cell tag without an id or a style, or
   with anything but white space before it. *)
requireNoMergedCell[ body_String ] :=
    If[ StringContainsQ[ body, $$nextCellTag ],
        refuse[ "`1` has a </cell> and another cell tag after it in its body, since a quote or a (* before them starts \
a string or a comment, which goes on until a line starts with a cell tag. Start each cell tag at the start of a line, \
with no spaces before it. A </cell> that is content is written &lt;/cell> in text." ]
    ];

requireNoMergedCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*plainContent*)
plainContent // beginDefinition;

(* A plain string is the body as it is, without the markers of a selection. No string is read in it, so the markers are
   taken out everywhere: CellToString writes a plain string that has the text of a marker in <RawBoxes>, with an escape,
   as it does any string that it could not write as it is. *)
plainContent[ marked_String ] :=
    With[ { body = StringDelete[ marked, $$selectionMarker ] },
        Replace[
            StringCases[ body, RegularExpression[ "(?si)\\A" <> $rawBoxesTag <> "\\z" ] :> rawData[ "$1" ] ],
            {
                { original[ string_String ] } :> string,
                { string_String } :> (requireInert @ string; string),
                _ :> (requireInert @ body; body)
            }
        ]
    ];

plainContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Originals*)
originalOr // beginDefinition;
originalOr // Attributes = { HoldRest };

(* A piece that CellToString recorded is put back as it was. It is the user's own content, which is marked with
   original so that it is not checked. The records of the cell itself are looked up first, then those of the other
   cells: a text that stands for different boxes there is not used. *)
originalOr[ text_String, new_ ] :=
    With[ { own = Lookup[ $originals, $cellID, <| |> ] },
        Replace[
            If[ KeyExistsQ[ own, text ], own @ text, Lookup[ sharedOriginals[ ], text, None ] ],
            { None :> new, boxes_ :> original @ boxes }
        ]
    ];

originalOr // endDefinition;


sharedOriginals // beginDefinition;

sharedOriginals[ ] := Replace[
    $sharedOriginals,
    None :> ($sharedOriginals = Merge[ Values @ $originals, Replace[ { { boxes_ .. } :> boxes, _ -> None } ] ])
];

sharedOriginals // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Text*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*textContent*)
textContent // beginDefinition;

(* A marker of the default markdown at the start of the body says what the style of the cell says already ("## " in a
   heading, "- " in an item), and is not content. One piece that is not text is the content of a cell of boxes, which
   CellToString writes that way (a formula in a DisplayFormula cell, or the template of a function's usage in a
   UsageInputs cell of a resource definition notebook). So is a grid in a TableNotes cell, but not a Markdown table: that
   is an inline cell, and without its style it would be read as raw boxes. Other content has the form that the cell had:
   a string, TextData of one item, or TextData of a list.
   In a structured notebook, the usage is template input also without backticks around it, and rows of a table are the
   grid of a TableNotes cell. *)
textContent[ body_String, old_, { ___, "UsageInputs", ___ } ] /; structuredNotebookQ[ ] && StringFreeQ[ body, "`" | $$cellSyntaxTag ] :=
    BoxData @ templateBoxes @ body;

textContent[ body_String, old_, { ___, "TableNotes", ___ } ] /; structuredNotebookQ[ ] && StringStartsQ[ body, "|" ] :=
    BoxData @ tableNotesBoxes[ body, old ];

textContent[ body_String, old_, styles_List ] :=
    With[ { items = checkedItems @ textItems @ StringDelete[ StringDelete[ body, $$selectionMarker ], StartOfString ~~ bodyMarker @ styles ] },
        Which[
            items === { },
                "",
            MatchQ[ items, { Except[ _String ] } ] && (MatchQ[ old, Cell[ _BoxData, ___ ] ] || IntersectingQ[ styles, $boxContentStyles ]),
                Replace[ First @ items, { Cell[ content_BoxData, ___ ] :> content, box_ :> BoxData @ box } ],
            MatchQ[ items, { Cell[ BoxData[ _GridBox ] ] } ] && MemberQ[ styles, "TableNotes" ],
                items[[ 1, 1 ]],
            MatchQ[ items, { _String } ] && ! MatchQ[ old, Cell[ _TextData, ___ ] ],
                First @ items,
            MatchQ[ items, { _ } ] && MatchQ[ old, Cell[ TextData[ Except[ _List ], ___ ], ___ ] ],
                TextData @@ items,
            True,
                TextData @ items
        ]
    ];

textContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*checkedItems*)
checkedItems // beginDefinition;

(* Everything that is not the user's own content is checked, and then the marks of the user's content are taken off *)
checkedItems[ items_List ] := (
    requireInert @ TextData[ items /. _original -> "" ];
    DeleteCases[ joinStrings[ items /. original[ box_ ] :> box ], "" ]
);

checkedItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*textItems*)
textItems // beginDefinition;
textItems[ text_String ] :=
    With[ { rules = If[ structuredNotebookQ[ ], Join[ $literalCodeRules, $textPieceRules ], $textPieceRules ] },
        Flatten @ Map[ textItem, joinStrings @ StringSplit[ text, rules ] ]
    ];

textItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*textItem*)
textItem // beginDefinition;

textItem[ text_String ] := (
    requireNoTag @ text;
    requireInertText[ text, $$linearSyntaxInText ];
    StringReplace[ text, $textEscapes ]
);

textItem[ rawPiece[ text_String ] ] := inlineBox @ rawData @ text;
textItem[ uriPiece[ uri_String ] ] := inlineBox @ uriBoxes @ uri;
textItem[ piece_iconizePiece ] := inlineBox @ iconizedBoxes @ piece;
(* In a structured notebook, inline code and links that the cell itself does not have are made new: the boxes of other cells
   can be of an older form. *)
textItem[ markdownPiece[ type: "Code" | "LiteralCode" | "Link", markdown_String, parts___String ] ] /; structuredNotebookQ[ ] :=
    With[ { own = Lookup[ $originals, $cellID, <| |> ] },
        If[ KeyExistsQ[ own, markdown ], original @ own @ markdown, markdownBoxes[ type, parts ] ]
    ];

textItem[ markdownPiece[ type_String, markdown_String, parts___String ] ] := originalOr[ markdown, markdownBoxes[ type, parts ] ];

textItem[ evalPiece[ arguments__String ] ] :=
    Replace[ evaluatedBoxes @ arguments, original[ boxes: Except[ _Cell ] ] :> original @ Cell @ BoxData @ boxes ];

textItem // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inlineBox*)
inlineBox // beginDefinition;

(* Boxes as an item of text. The front end only takes text there (see textItemQ): any other box directly in TextData,
   also inside of a StyleBox or of a link, corrupts the cell, so it goes into an inline cell. The user's own content
   is put back as it is if it is text, which boxes that were recorded in code are not. A new row of tokens is code, in
   an inline cell. *)
inlineBox[ original[ box_ ] ] := original @ If[ textItemQ @ box, box, Cell @ BoxData @ box ];
inlineBox[ box: Except[ _RowBox ]? textItemQ ] := box;
inlineBox[ boxes_ ] := Cell @ BoxData @ boxes;

inlineBox // endDefinition;


textItemQ // beginDefinition;

(* True for what the front end takes as an item of text or inside of one: strings, inline cells, the boxes that show
   one of its values (they are only in the user's own content), and a StyleBox, a link or a row of those. *)
textItemQ[ _String | _Cell | _ValueBox | _CounterBox | _OptionValueBox ] := True;
textItemQ[ (StyleBox | ButtonBox)[ item_, ___ ] ] := textItemQ @ item;
textItemQ[ RowBox[ items_List ] ] := AllTrue[ items, textItemQ ];
textItemQ[ _ ] := False;

textItemQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*longNameCharacter*)
longNameCharacter // beginDefinition;

(* The character of \[Name] or \:xxxx, or the text itself if there is no such character *)
longNameCharacter[ name_String ] := Replace[ Quiet @ ToExpression[ "\"" <> name <> "\"" ], Except[ _String ] :> name ];

longNameCharacter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*markdownBoxes*)
markdownBoxes // beginDefinition;

(* What new markdown becomes. Nothing here changes the text that a piece holds: the chat formatter is only used for
   tables, since it also turns inline code into links, and digits in a formula into text. *)
markdownBoxes[ "Code", code_String ] /; structuredNotebookQ[ ] := templateCell @ code;
markdownBoxes[ "Code", code_String ] := Cell[ BoxData @ code, "InlineCode" ];
markdownBoxes[ "LiteralCode", code_String ] := literalCell @ code;

(* Models write an argument as *list* too: *)
markdownBoxes[ "Emphasis", "*" | "_", name_String ] /; structuredNotebookQ[ ] && StringMatchQ[ name, RegularExpression[ "[a-z]\\w*" ] ] :=
    templateCell @ name;

(* Emphasis and the label of a link can hold other pieces. The style goes to each run of text, as the front end has
   it. Two markers of asterisks or underscores are bold, one is italic and three are both. *)
markdownBoxes[ "Emphasis", marker_String, text_String ] :=
    With[ { count = If[ StringStartsQ[ marker, "~" ], 0, StringLength @ marker ] },
        Map[
            emphasized[ #, Pick[ $emphasisOptions, { count >= 2, OddQ @ count, count === 0 } ] ] &,
            textItems @ text
        ]
    ];

(* The label ends at the last "](" *)
markdownBoxes[ "Link", link_String ] :=
    Replace[
        StringCases[ link, StartOfString ~~ "[" ~~ label__ ~~ "](" ~~ url__ ~~ ")" ~~ EndOfString :> { label, url } ],
        {
            { { label_, url_ } } /; StringStartsQ[ url, "paclet:" ] && structuredNotebookQ[ ] :>
                templateLinkCell[ label, url ],
            { { label_, url_ } } /; StringStartsQ[ url, "paclet:" ] :>
                ButtonBox[ linkLabel @ label, BaseStyle -> "Link", ButtonData -> url ],
            { { label_, url_ } } :>
                ButtonBox[ linkLabel @ label, BaseStyle -> "Hyperlink", ButtonData -> { URL @ url, None }, ButtonNote -> url ]
        }
    ];

markdownBoxes[ "Math", tex_String ] :=
    Replace[
        makeTeXBoxes @ tex,
        {
            RawBoxes[ formula: TemplateBox[ KeyValuePattern[ "state" -> "Boxes" ], "TeXAssistantTemplate", ___ ] ] :>
                Cell @ BoxData @ FormBox[ formula, TraditionalForm ],
            _ :> refuse[ "`1` has LaTeX that could not be read: `2`", quoted @ tex ]
        }
    ];

(* A table is made by the chat formatter. Code in a table (inline code and the text of a table cell) stays the text
   that it is and is not typeset, as inline code is anywhere else in a body. A caller's settings for reading cells are
   not meant for what the formatter reads on the way. The formatter has no escape for long names, so they are read
   first. *)
markdownBoxes[ "Table", table_String ] :=
    With[ { text = tableText @ StringReplace[ table, { "\\\\" -> "\\\\", name: $$longName :> longNameCharacter @ name } ] },
        Replace[
            Block[ { $includeCellXML = False, $preserveCellBoxes = False, wlStringToBoxes = # & },
                FormatChatOutput[ text, <| "Status" -> "Finished" |> ]
            ],
            {
                RawBoxes @ Cell[ TextData[ items_, ___ ], ___ ] :> preprocessExplodedCells @ Flatten @ { items },
                _ :> table
            }
        ]
    ];

markdownBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tableText*)
tableText // beginDefinition;

(* The text of a table as the chat formatter gets it. The formatter has rules of its own for URIs, images and code
   blocks, which are not the writer's, and the rule for text holds in a table as it does anywhere. So the text has none
   of these and no linear syntax, as it is typed and with its entities read (the formatter reads them first): an image
   link is a link (also in inline code, where its ! is lost), and the rest is refused. *)
tableText[ text_String ] :=
    With[ { links = StringReplace[ text, "!" ~~ link: $$markdownLink :> link ] },
        With[ { read = importHTMLEntities @ links },
            requireInertText[ read, $$linearSyntaxInText ];
            Replace[
                StringCases[ read, $$attachmentURI | "```" | ("![" ~~ Shortest[ ___ ] ~~ "](" ~~ Except[ ")" ].. ~~ ")"), 1 ],
                {
                    { "```" } :> refuse[ "`1` has three backticks in a table, where they are not read. Inline code is \
in single backticks." ],
                    { uri_ } /; StringMatchQ[ uri, $$attachmentURI ] :> refuse[ "`1` has the URI `2` in a table, \
where a URI is not read. Write it as <!`2`!> in the text of the cell, outside of the table.", uri ],
                    { _ } :> refuse[ "`1` has an image link in a table that could not be read. Write it as \
[label](address), without line breaks or spaces in the address." ]
                }
            ]
        ];
        links
    ];

tableText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*emphasized*)
emphasized // beginDefinition;

(* Inline cells and the user's own content keep their style *)
emphasized[ text_String, options_List ] := StyleBox[ text, Sequence @@ options ];

emphasized[ StyleBox[ text_, inner: (Alternatives @@ $emphasisOptions).. ], options_List ] :=
    StyleBox[ text, Sequence @@ Select[ $emphasisOptions, MemberQ[ Join[ options, { inner } ], # ] & ] ];

emphasized[ ButtonBox[ label_, rest___ ], options_List ] := ButtonBox[ emphasized[ label, options ], rest ];
emphasized[ other_, _List ] := other;

emphasized // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*linkLabel*)
linkLabel // beginDefinition;

(* Clicking a cell in a button doesn't press the button, so inline code in a label is styled text. The front end stores
   code of more than one token as a RowBox, so code that the notebook already has can be one: *)
linkLabel[ label_String ] /; structuredNotebookQ[ ] := Block[ { $structuredNotebook = None }, linkLabel @ label ];

linkLabel[ label_String ] := Replace[
    joinStrings[
        textItems @ label /. Cell[ BoxData[ code_? codeTokensQ ] | code_String, "InlineCode", ___ ] :>
            StyleBox[ StringJoin @ Cases[ code, _String, { 0, Infinity } ], "InlineCode" ]
    ],
    { { item_ } :> item, items_List :> RowBox @ items }
];

linkLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Code*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*codeContent*)
codeContent // beginDefinition;

(* The front end tokenizes the code, with the boxes of tags and URIs in their places.
   - New code that has the tokens of the existing code one for one, and differs only in names, numbers and strings,
     changes those tokens in the content that the cell has, so that every box and every RowBox of the cell is kept.
   - Other code is the boxes that the front end makes of it.
   $spaced says whose spaces the code has: CellToString's around operators, which are taken out, or its own, which are
   all kept (a Code cell and code with spacing of its own, as it is read). *)
codeContent[ body_String, old_, styles_List ] :=
    Module[ { parts, pieces, tokens, oldBoxes, oldTokens, changes },
        parts = Replace[
            StringSplit[ body, $codePieceRules ],
            piece_iconizePiece /; needsSemicolonQ @ piece && originalOr[ First @ piece, None ] === None :> Sequence[ piece, ";" ],
            { 1 }
        ];
        Scan[ requireNoTag, Cases[ parts, _String ] ];
        (* The front end reads linear syntax in what it tokenizes, so it does not get any: *)
        Scan[ requireInertText[ #, $$linearSyntax ] &, Cases[ parts, text_String | literal[ text_String ] :> text ] ];
        pieces = codePiece /@ DeleteCases[ parts, _String | _literal ];
        tokens = codeTokens[ parts, pieces ];
        (* The user's own content is not checked: a piece, or a template of the cell inside of one (see rawData) *)
        requireInert @ BoxData @ { tokens, pieces /. _original -> "" };
        pieces = pieces /. original[ boxes_ ] :> boxes;
        oldBoxes = Replace[ old, { Cell[ BoxData[ boxes_, ___ ], ___ ] :> boxes, _ :> { } } ];
        Block[ { $spaced = ! (MemberQ[ styles, "Code" ] || ownSpacingQ @ old) },
            changes = If[ MatchQ[ old, Cell[ _BoxData, ___ ] ], changedLeaves[ oldBoxes, tokens, pieces ], $Failed ];
            If[ ListQ @ changes,
                (* ReplacePart does not replace a whole expression: *)
                MapAt[ Replace[ changes, { { { } -> token_ } :> token, _ :> ReplacePart[ #, changes ] } ] &, First @ old, 1 ],
                (* The tokens of the existing cell, without what is inside of its other boxes: *)
                oldTokens = Cases[ Extract[ oldBoxes, leafPositions @ oldBoxes ], _String ];
                Block[
                    {
                        $lineBreak          = Which[
                            MemberQ[ oldTokens, "\[IndentingNewLine]" ], "\[IndentingNewLine]",
                            MemberQ[ oldTokens, "\n" ] || MemberQ[ styles, "Code" ], "\n",
                            True, "\[IndentingNewLine]"
                        ],
                        $operatorCharacters = Association @ KeyValueMap[
                            If[ MemberQ[ oldTokens, #1 ] && ! MemberQ[ oldTokens, #2 ], #2 -> #1, Nothing ] &,
                            $operatorASCIIForms
                        ]
                    },
                    BoxData[ codeStatements @ tokens /. piece[ i_ ] :> pieces[[ i ]] ]
                ]
            ]
        ]
    ];

codeContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requireNoFence*)
requireNoFence // beginDefinition;

(* Models fence code out of habit, but a code body is the code alone. A body that starts with three backticks or ends
   with a line of them is refused: that is never code, since a line at the start or the end of the body can't be
   inside of a string or a comment that the body closes. The backticks of the message are a parameter, since the
   template would read them as a slot. *)
requireNoFence[ body_String ] :=
    If[ StringMatchQ[ StringDelete[ body, $$selectionMarker ], $$fencedCode ],
        refuse[ "`1` has its code in a Markdown code fence. Write the code without the `2` lines: the style of the cell \
makes it code.", "```" ]
    ];

requireNoFence // endDefinition;

$$fencedCode = (WhitespaceCharacter... ~~ "```" ~~ ___) | (___ ~~ "\n" ~~ WhitespaceCharacter... ~~ "```" ~~ "`"... ~~ WhitespaceCharacter...);

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codePiece*)
codePiece // beginDefinition;
codePiece[ rawPiece[ text_String ] ] := rawData @ text;
codePiece[ uriPiece[ uri_String ] ] := uriBoxes @ uri;
codePiece[ evalPiece[ arguments__String ] ] := evaluatedBoxes @ arguments;
codePiece[ piece_iconizePiece ] := iconizedBoxes @ piece;
codePiece // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeTokens*)
codeTokens // beginDefinition;

(* The boxes that the front end makes of the code, with piece[ i ] where the boxes of the i-th tag or URI go. The front
   end keeps every token as it is typed and repairs nothing. With ShowStringCharacters it also keeps the escapes of a
   string as they are. It gets a box in the place of each piece, which it keeps as one token: the boxes of the piece if
   they are an operator with limits, so that it groups what follows as it does for that operator, and an operand
   otherwise. The front end can change the boxes that it gets, so they are only found by their order. *)
codeTokens[ parts_List, pieces_List ] := Enclose[
    Module[ { i = 0, row, boxes, positions },
        row = joinStrings @ Replace[ parts, { literal[ text_ ] :> text, Except[ _String ] :> standIn @ pieces[[ ++i ]] }, { 1 } ];
        boxes = If[ MatchQ[ row, { } | { "" } ],
            "",
            Replace[
                usingFrontEnd @ MathLink`CallFrontEnd @ FrontEnd`ReparseBoxStructurePacket @ StyleBox[
                    RowBox @ row,
                    ShowStringCharacters -> True
                ],
                StyleBox[ tokens_, ___ ] :> tokens
            ]
        ];
        positions = If[ pieces === { }, { }, leafPositions @ boxes ];
        positions = Pick[ positions, StringQ /@ Extract[ boxes, positions ], False ];
        ConfirmAssert[ Length @ positions === Length @ pieces, "Pieces" ];
        (* ReplacePart does not replace a whole expression: *)
        If[ positions === { { } }, piece[ 1 ], ReplacePart[ boxes, Thread[ positions -> Array[ piece, Length @ positions ] ] ] ]
    ],
    throwInternalFailure
];

codeTokens // endDefinition;


standIn // beginDefinition;
standIn[ original[ boxes_ ] ] := standIn @ boxes;
standIn[ boxes: $$scriptedOperator ] := boxes /. original[ box_ ] :> box;
standIn[ _ ] := $operand;
standIn // endDefinition;


operatorCharacterQ // beginDefinition;
operatorCharacterQ[ char_String ] := StringLength @ char === 1 && ! Internal`SymbolNameQ @ char && ! DigitQ @ char;
operatorCharacterQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*leafPositions*)
leafPositions // beginDefinition;

(* The positions of the leaves of code in their order: the tokens, and the boxes that are not rows *)
leafPositions[ boxes_ ] := leafPositions[ boxes, { } ];

leafPositions[ RowBox[ items_List ], position_List ] :=
    Join @@ MapIndexed[ leafPositions[ #1, Join[ position, { 1 }, #2 ] ] &, items ];

leafPositions[ items_List, position_List ] := Join @@ MapIndexed[ leafPositions[ #1, Join[ position, #2 ] ] &, items ];
leafPositions[ _, position_List ] := { position };

leafPositions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Tokens*)
spaceQ // beginDefinition;
spaceQ[ token_String ] := StringMatchQ[ token, (" " | "\t").. ];
spaceQ[ _ ] := False;
spaceQ // endDefinition;


operandQ // beginDefinition;

(* True for a token that code can have another one of in its place without being grouped differently: a name, a
   number, a string, a pattern, a slot or an output (%) *)
operandQ[ token_String ] := Or[
    StringStartsQ[ token, RegularExpression[ "[\\w$`#%\"]|\\.\\d" ] ],
    token =!= "" && First @ ToCharacterCode @ token > 127 && Internal`SymbolNameQ @ StringTake[ token, 1 ]
];

operandQ[ _ ] := False;

operandQ // endDefinition;


tokenText // beginDefinition;
tokenText[ token_String ] := Lookup[ $tokenTexts, token, token ];
tokenText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*changedLeaves*)
changedLeaves // beginDefinition;

(* The leaves of the existing code that the new code changes, as { position -> token, ... }, or $Failed if the new code
   is not the existing code with other names, numbers and strings. A leaf can be several tokens of the new code ("[["
   as one character, "x_:" of older versions). *)
changedLeaves[ old_, new_, pieces_List ] :=
    Module[ { positions, leaves, compared, tokens, count, j = 1, span, changes = { } },
        positions = leafPositions @ old;
        leaves    = Extract[ old, positions ];
        compared  = comparedQ[ #, MemberQ[ leaves, "\[IndentingNewLine]" ] ] &;
        tokens    = Replace[ Extract[ new, leafPositions @ new ], piece[ i_ ] :> piece @ pieces[[ i ]], { 1 } ];
        tokens    = Pick[ tokens, compared @ tokens ];
        count     = Length @ tokens;
        MapThread[
            Function[ { position, leaf },
                Which[
                    j > count,
                        Return[ $Failed, Module ],
                    tokens[[ j ]] === piece @ leaf,
                        j++,
                    StringQ @ leaf && (span = tokenSpan[ tokenText @ leaf, tokens, j ]) > 0,
                        j += span,
                    operandQ @ leaf && operandQ @ tokens[[ j ]],
                        AppendTo[ changes, position -> tokens[[ j++ ]] ],
                    True,
                        Return[ $Failed, Module ]
                ]
            ],
            Pick[ #, compared @ leaves ] & /@ { positions, leaves }
        ];
        If[ j === count + 1, changes, $Failed ]
    ];

changedLeaves // endDefinition;


comparedQ // beginDefinition;

(* Which tokens are compared. Spaces are not, except in code that keeps its own: there only the ones at the start of a
   line are not if the code has \[IndentingNewLine], since reading writes the indentation after that. *)
comparedQ[ { }, _ ] := { };

comparedQ[ tokens_List, indented_ ] := MapThread[
    ! spaceQ @ #1 || ! ($spaced || indented && MatchQ[ #2, "\n" | "\[IndentingNewLine]" ]) &,
    { tokens, Prepend[ Most @ tokens, None ] }
];

comparedQ // endDefinition;


tokenSpan // beginDefinition;

(* How many tokens from the j-th on make the text together, or 0 *)
tokenSpan[ text_String, tokens_List, j_Integer ] :=
    Module[ { made = "", span = 0 },
        While[ j + span <= Length @ tokens && StringQ @ tokens[[ j + span ]] && StringLength @ made < StringLength @ text,
            made = made <> tokenText @ tokens[[ j + span++ ]]
        ];
        If[ made === text, span, 0 ]
    ];

tokenSpan // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*codeStatements*)
codeStatements // beginDefinition;

(* A line break outside of brackets separates statements. The front end gives it as an item of the outermost row, whose
   other items are then whole expressions. (In a row with an operator the line break is in the middle of one
   expression: a +, a line break, b.) The content is then the list that the front end makes of typed statements, with
   the line breaks between them. In one RowBox the kernel would read \[IndentingNewLine] as a space, and the statements
   as a product. *)
codeStatements[ boxes_RowBox ] :=
    With[ { items = statementItems @ boxes },
        If[ MemberQ[ items, "\n" ] && NoneTrue[ items, operatorQ ],
            Flatten[
                Map[
                    Function[ line,
                        If[ MatchQ[ line, { "\n".. } ],
                            line /. "\n" -> $lineBreak,
                            Replace[
                                codeBoxes @ RowBox @ If[ $lineBreak === "\n", line, Replace[ line, { _? spaceQ.., rest___ } :> { rest } ] ],
                                { RowBox @ { } -> { }, RowBox @ { box_ } :> box }
                            ]
                        ]
                    ],
                    SplitBy[ items, # === "\n" & ]
                ],
                1
            ],
            codeBoxes @ boxes
        ]
    ];

codeStatements[ boxes_ ] := codeBoxes @ boxes;

codeStatements // endDefinition;


statementItems // beginDefinition;

(* The items of the outermost row. The front end puts what follows white space or a comment at the start of the code
   into a row of its own. If that row is whole expressions on several lines, its items are in its place. *)
statementItems[ RowBox[ items_List ] ] :=
    Flatten @ Replace[
        items,
        row: RowBox[ inner_List ] /; MemberQ[ inner, "\n" ] && NoneTrue[ inner, operatorQ ] :> statementItems @ row,
        { 1 }
    ];

statementItems // endDefinition;


operatorQ // beginDefinition;
operatorQ[ token_String ] := token =!= "\n" && ! spaceQ @ token && ! operandQ @ token;
operatorQ[ _ ] := False;
operatorQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*codeBoxes*)
codeBoxes // beginDefinition;

(* Code that is one token *)
codeBoxes[ token_String ] := First[ codeRow @ { token }, "" ];

(* A comment keeps its spaces, and its operators as they are written *)
codeBoxes[ RowBox[ items: { "(*", ___, "*)" } ] ] :=
    Block[ { $spaced = False, $operatorCharacters = <| |> }, RowBox @ codeRow @ items ];

(* Part brackets are the characters if the cell used the characters *)
codeBoxes[ RowBox[ items_List ] ] :=
    Replace[
        RowBox @ codeRow @ items,
        RowBox @ { a___, "[", RowBox @ { "[", b___, "]" }, "]", c___ } /; KeyExistsQ[ $operatorCharacters, "[[" ] :>
            RowBox @ { a, "\[LeftDoubleBracket]", b, "\[RightDoubleBracket]", c }
    ];

codeBoxes[ box_ ] := box;

codeBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeRow*)
codeRow // beginDefinition;

codeRow[ { } ] := { };

(* A line break is the one that the cell uses. After a \[IndentingNewLine] the front end indents the line itself, so
   the indentation that is written is left out. *)
codeRow[ items_List ] :=
    Module[ { indented = False },
        DeleteCases[
            MapThread[
                Function[ { item, previous, next },
                    Which[
                        indented && spaceQ @ item,
                            indented = False; "",
                        item === "\n",
                            indented = $lineBreak === "\[IndentingNewLine]"; $lineBreak,
                        StringQ @ item,
                            indented = False; cellToken[ item, previous, next ],
                        True,
                            indented = False; codeBoxes @ item
                    ]
                ],
                { items, Prepend[ Most @ items, None ], Append[ Rest @ items, None ] }
            ],
            ""
        ]
    ];

codeRow // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellToken*)
cellToken // beginDefinition;

(* A token as the cell has it. The spaces that CellToString writes are taken out: one on each side of an infix operator
   and one after a comma. A written space can be part of a longer token of spaces, so it is taken out of the token. *)
cellToken[ token_String, previous_, next_ ] /; $spaced && (StringStartsQ[ token, " " ] || StringEndsQ[ token, " " ]) :=
    StringDelete[
        token,
        {
            If[ KeyExistsQ[ $spaceAfter, previous ], StartOfString ~~ " ", Nothing ],
            If[ KeyExistsQ[ $spaceBefore, next ], " " ~~ EndOfString, Nothing ]
        }
    ];

(* An operator is the character if the cell only used the character *)
cellToken[ token_String, _, _ ] := Lookup[ $operatorCharacters, token, token ];

cellToken // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tags and URIs*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*requireNoTag*)
requireNoTag // beginDefinition;

requireNoTag[ text_String ] :=
    Replace[
        StringCases[ text, $$strayTag :> { "$1", "$2" }, 1 ],
        { { slash_, name_ } } :> refuse[
            "`1` has the tag <`2``3`> without the tag that `4` it. Write both tags, with what they hold between \
them. If the tag is meant as text, write it as &lt;`2``3`> in text. In code it is text inside of a string or a comment.",
            slash,
            name,
            If[ slash === "", "closes", "opens" ]
        ]
    ];

requireNoTag // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*rawData*)
rawData // beginDefinition;

(* Recorded boxes are found by their exact text, and a line break before an expression is read as an expression of its
   own, so white space around the boxes is taken off first (GH#2175). *)
rawData[ text_String ] /; StringTrim @ text =!= text := rawData @ StringTrim @ text;

(* The boxes that the text between <RawBoxes> tags stands for: what was recorded for it when it was read, marked as the
   user's own, or else what the model wrote, which has to pass the rule for its data (see checkedData) and be boxes
   (see requireBoxes). The value is held from checkedData on, so that a Sequence is one value.
   A TemplateBox that the existing cell holds is not the model's, also in boxes that the model changed around it: a
   string stands for it while the rest is read and checked, and the template of the cell is written in its place,
   marked as the user's own. *)
rawData[ text_String ] := originalOr[
    text,
    Replace[
        ownTemplates @ $existingCell,
        { inText_, inData_ } :> ReplaceAll[
            requireBoxes[
                HoldComplete @@ { checkedData[ heldData[ StringReplace[ text, inText ], "<RawBoxes>", text ], "<RawBoxes>", text ] },
                text
            ],
            inData
        ]
    ]
];

rawData // endDefinition;


(* With the user's session as the evaluator the rule for data does not apply, and <RawBoxes> are evaluated as they
   are: what they give has to be boxes, as the result of a <ToBoxes> tag has to be. An expression is not
   (Graphics[...], Style[...], Null after a ;). A Cell is an inline cell of text.
   The boxes go into the BoxData of a cell, and the front end shows BoxData or TextData in there as an error, so with
   any evaluator a BoxData around them is taken off and TextData is refused. *)
requireBoxes // beginDefinition;
requireBoxes[ HoldComplete[ BoxData[ data_ ] ], text_String ] := requireBoxes[ HoldComplete @ data, text ];
requireBoxes[ HoldComplete[ data: _Cell | _? boxDataQ ], _String ] := data;
requireBoxes[ HoldComplete[ data: Except[ _BoxData | _TextData ] ], _String ] /; ! sessionEvaluatorQ[ ] := data;
requireBoxes[ _HoldComplete, text_String ] := refuse[ $notBoxesText, "<RawBoxes>", quoted @ text ];
requireBoxes // endDefinition;


(* The templates of a cell as two lists of rules: from the text of each template to the text of the string that stands
   for it, and from the strings to the templates. A template is found by its text as CellToString writes it, so
   nothing of the user's is read or evaluated again, and a template of the model's is never taken for one of them.
   Not found: a template whose text <RawBoxes> has with an escape (it holds the text of a tag or of a URI). *)
ownTemplates // beginDefinition;

ownTemplates[ cell_ ] := With[ { templates = DeleteDuplicates @ Cases[ cell, _TemplateBox, Infinity ] },
    With[ { strings = Array[ "Template " <> ToString @ # <> " of the cell" &, Length @ templates ] },
        { Thread[ (inputFormLine /@ templates) -> (inputFormLine /@ strings) ], Thread[ strings -> original /@ templates ] }
    ]
];

ownTemplates // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*heldData*)
heldData // beginDefinition;

(* The expression that a text is, held. Nothing is evaluated and no symbol is made to get it:
   - Linear syntax is evaluated when it is parsed, also when the result is held, so it is refused before that.
   - CodeParser reads the text without making symbols. Only names of System` symbols that exist are let through.
   With the user's session as the evaluator (sessionEvaluatorQ) any symbol is let through, and made in $Context, as
   the evaluator makes the symbols of code. *)
heldData[ text_String, what_String, shown_String ] := (
    requireInertText[ text, $$linearSyntax ];
    If[ sessionEvaluatorQ[ ],
        Quiet @ Check[ ToExpression[ text, InputForm, HoldComplete ], $Failed ],
        needsPackage[ "CodeParser`" ];
        Scan[
            Function[ name,
                If[ StringContainsQ[ name, "`" ] || ! NameQ[ "System`" <> name ],
                    refuse[ "`1` has `2` with the symbol `3`, which is not written: boxes and plain data can only \
have symbols of the System context that exist, without a context mark: `4`", what, name, quoted @ shown ]
                ]
            ],
            Cases[ CodeParser`CodeTokenize @ text, CodeParser`LeafNode[ Symbol, name_String, _ ] :> name ]
        ];
        Block[ { $Context = $dataContext, $ContextPath = { "System`" } },
            Quiet @ Check[ ToExpression[ text, InputForm, HoldComplete ], $Failed ]
        ]
    ]
);

heldData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*checkedData*)
checkedData // beginDefinition;

(* What the model writes as an expression is only boxes and plain data (see dataQ): the kernel evaluates what it reads
   from a notebook, and the front end runs dynamic content when it shows it. The data is evaluated once it is known to
   be plain: an association and a fraction are only then what they are. With the user's session as the evaluator
   (sessionEvaluatorQ) it is not checked, and is evaluated as it is (<RawBoxes> still have to give boxes, see
   requireBoxes). *)
checkedData[ held: HoldComplete[ _ ], what_String, text_String ] := (
    If[ ! sessionEvaluatorQ[ ] && ! dataQ @ held,
        refuse[ If[ FreeQ[ held, TemplateBox ], $notDataText, $templateText ], what, quoted @ text ]
    ];
    ReleaseHold @ held
);

checkedData[ _, what_String, text_String ] :=
    refuse[ "`1` has `2` that are not a Wolfram Language expression: `3`", what, quoted @ text ];

checkedData // endDefinition;


$notDataText = "\
`1` has `2` that are not only boxes and plain data, so they are not written. Allowed: boxes that typeset (RowBox, \
FractionBox, StyleBox, GridBox and the like) with strings, numbers, lists, rules, associations, colors and System \
symbols without a value. Not allowed: a dynamic box, graphics, an option that holds code (ButtonFunction, \
CellEventActions and the like), linear syntax in a string, a TagBox whose tag is not a string, a \
ButtonBox that is not a link (BaseStyle -> \"Hyperlink\" with ButtonData), and any other function or symbol with a \
value. What was written: `3`";

$notBoxesText = "\
`1` has `2` that are not boxes, so they are not written. Write the boxes themselves (RowBox, StyleBox, GridBox and the \
like), or write the expression as <ToBoxes>expr</ToBoxes>. What was written: `3`";

$templateText = "\
`1` has `2` with a TemplateBox, which is not written: a template shows and does what its stylesheet style says, which \
can run code on a click. Only a TemplateBox that the cell already has is kept: copy it unchanged from the cell as it \
was read, or leave it out. What was written: `3`";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dataQ*)
dataQ // beginDefinition;

(* The rule for data that the model writes (<RawBoxes>, new options, results of a sandboxed evaluator): True for a
   held expression that does nothing when it is shown, evaluated or clicked. Every head is one of plain data, every
   symbol is inert, no option holds code, no box acts and no string has linear syntax (which the front end reads in the
   text of boxes). An association that is already made (atomic) only has strings as keys, which the other tests don't
   look at; one that is not made yet is the parts that they look at.
   Nothing of it is evaluated here. *)
dataQ[ held_HoldComplete ] :=
    With[ { data = held /. $$arithmetic -> 0 },
        And[
            FreeQ[ data, a_Association /; AtomQ @ Unevaluated @ a && ! MatchQ[ Keys[ a, HoldComplete ], { HoldComplete[ _String ]... } ] ],
            FreeQ[ data, $$codeOption | $$actingBox | _String? (StringContainsQ[ $$linearSyntax ]) ],
            FreeQ[ data, _Symbol? activeSymbolQ, { 1, Infinity }, Heads -> True ],
            FreeQ[ data, head_[ ___ ] /; ! MatchQ[ Unevaluated @ head, $$dataHead ], { 1, Infinity } ]
        ]
    ];

dataQ // endDefinition;


activeSymbolQ // beginDefinition;
activeSymbolQ // Attributes = { HoldAllComplete };

(* True for a symbol that is not just itself when it is evaluated: one outside of System`, a variable of the system
   ($SessionID, $Assumptions) and a symbol with a value of its own (Now, a function that is loaded when its name is
   evaluated). OwnValues gives the value without evaluating the symbol. A value that is plain data itself is let
   through: the named colors (Red is RGBColor[1, 0, 0]) and Infinity. Of the 7,630 System` symbols of 16.0 without a
   $, none is changed by evaluation without having a value that OwnValues shows. *)
activeSymbolQ[ symbol_Symbol ] := Or[
    Context @ Unevaluated @ symbol =!= "System`",
    StringStartsQ[ SymbolName @ Unevaluated @ symbol, "$" ],
    Replace[
        Quiet @ OwnValues @ symbol,
        { { } -> False, { _ :> value_ } :> ! dataQ @ HoldComplete @ value, _ -> True }
    ]
];

activeSymbolQ // endDefinition;


codeOptionQ // beginDefinition;
codeOptionQ // Attributes = { HoldAllComplete };
codeOptionQ[ name_String ] := MemberQ[ $codeOptions, name ];
codeOptionQ[ name_Symbol ] := MemberQ[ $codeOptions, SymbolName @ Unevaluated @ name ];
codeOptionQ[ _ ] := False;
codeOptionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionEvaluatorQ*)
sessionEvaluatorQ // beginDefinition;

(* True if the chat has the evaluator tool and it runs code in the user's kernel ("Method" -> "Session", as in the
   Notebook Assistant). The model can run any code there, so what it writes is not checked for code: its data does
   not have to be plain (checkedData; <RawBoxes> only have to give boxes, see requireBoxes), it can name any symbol
   (heldData), and what is made of its text can be dynamic (requireInert). The checks of text (control characters, linear syntax), of the options that a tag never shows, and
   of the tags still apply. Without the tool the model runs no code, and the rules apply with any method. *)
sessionEvaluatorQ[ ] := toolSelectedQ[ "WolframLanguageEvaluator" ] && useSessionQ[ ];

sessionEvaluatorQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*requireInert*)
requireInert // beginDefinition;

(* The check of what is made of the text of a body or of an attribute, after it is made: typed text, and what
   markdown, the chat formatter and the front end make of it. (The user's own content is not checked, and data that
   the model wrote is checked by dataQ.)
   - Text has no control characters and no characters of linear syntax.
   - Boxes have no string with linear syntax, also as it is typed (the front end reads that in the text of boxes), no
     dynamic box and no option that holds code. With the user's session as the evaluator (sessionEvaluatorQ) they can
     have dynamic boxes and options that hold code. *)
requireInert[ text_String ] := requireInertText[ text, $$unwritableCharacter ];

requireInert[ TextData[ text_, ___ ] ] := (
    Scan[ requireInert, Cases[ Flatten @ { text }, _String ] ];
    requireInert @ BoxData @ DeleteCases[ Flatten @ { text }, _String ]
);

requireInert[ boxes_ ] := (
    requireInertText[ StringRiffle[ Cases[ boxes, _String, { 0, Infinity } ], "\n" ], $$linearSyntax ];
    If[ ! sessionEvaluatorQ[ ] && ! FreeQ[ boxes, $$dynamicHead[ ___ ] | $$codeOption ],
        refuse[ "`1` has boxes that would run code when the cell is shown (a dynamic box or an option that holds \
code), so they are not written." ]
    ]
);

requireInert // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requireInertText*)
requireInertText // beginDefinition;

(* The rule for text: no control characters, and nothing that the pattern finds, which is linear syntax in the form
   that the text could have it *)
requireInertText[ text_String, pattern_ ] :=
    Replace[
        StringCases[ text, pattern | $$controlCharacter, 1 ],
        {
            { found_ } /; StringMatchQ[ found, $$controlCharacter ] :>
                refuse[ "`1` has control characters, likely from broken escapes. Write the characters as they are." ],
            { found_ } :>
                refuse[ "`1` has linear syntax (`2`), which is not written. \
Write boxes as <RawBoxes> and a backslash that is text as \\\\.", StringReplace[ found, c: $$unwritableCharacter :> "\\:" <> IntegerString[ First @ ToCharacterCode @ c, 16, 4 ] ] ]
        }
    ];

requireInertText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateToBoxes*)
evaluateToBoxes // beginDefinition;

(* What a <ToBoxes> or <MakeBoxes> tag does: gives <| "Boxes" -> boxes, "Output" -> text |>, or a Failure with a
   message for the model. The code is given as text, so that it is parsed in the kernel of the evaluator tool (whose
   settings are those of the chat), where the URIs in it are filled in as for the tool. Code with a comma outside of
   brackets gives no boxes (ToBoxes gets too many arguments). *)
evaluateToBoxes[ code_String, form: "StandardForm" | "TraditionalForm", tag: "ToBoxes" | "MakeBoxes" ] :=
    Catch[
        Module[ { result, output, held },
            If[ ! toolSelectedQ[ "WolframLanguageEvaluator" ],
                refuse[ "`1` has a <`2`> tag, which needs the Wolfram Language evaluator tool. Without it, write the \
boxes themselves as <RawBoxes>.", tag ]
            ];
            result = WolframLanguageToolEvaluate[
                tag <> "[" <> code <> ", " <> form <> "]",
                { "Result", "String" },
                Sequence @@ Map[
                    # -> toolOptionValue[ "WolframLanguageEvaluator", # ] &,
                    { "Method", "AllowedReadPaths", "AllowedWritePaths", "AllowedExecutePaths" }
                ],
                "TimeConstraint"        -> $cellTagSeconds,
                "Line"                  -> None,
                "AppendURIInstructions" -> False
            ];
            output = Replace[ result, { KeyValuePattern[ "String" -> string_String ] :> string, _ :> "None" } ];
            held = Replace[ result, { KeyValuePattern[ "Result" -> HoldCompleteForm[ boxes_ ] ] :> HoldComplete @ boxes, _ :> None } ];
            (* A result that is not boxes (the evaluation failed or ran out of time) is told apart without evaluating it: *)
            If[ ! MatchQ[ held, HoldComplete[ _String | (_Symbol? boxNameQ)[ ___ ] ] ],
                refuse[
                    "`1`: <`2`> gave no boxes for `3`. The output of the evaluator: `4`",
                    tag,
                    quoted @ code,
                    StringTake[ output, UpTo[ 500 ] ]
                ]
            ];
            <| "Boxes" -> First @ resultBoxes[ held, "<" <> tag <> ">" ], "Output" -> output |>
        ],
        $refused
    ];

evaluateToBoxes // endDefinition;


(* True for the name of a box. The symbol is the head of a result that is held, so it is not evaluated. *)
boxNameQ // beginDefinition;
boxNameQ // Attributes = { HoldAllComplete };

boxNameQ[ symbol_Symbol ] :=
    Context @ Unevaluated @ symbol === "System`" && StringEndsQ[ SymbolName @ Unevaluated @ symbol, "Box" ];

boxNameQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluatedBoxes*)
evaluatedBoxes // beginDefinition;

(* The boxes of a <MakeBoxes> or <ToBoxes> tag, which have the check of results behind them *)
evaluatedBoxes[ tag_String, attributes_String, code_String ] :=
    Replace[
        evaluateToBoxes[
            code,
            Replace[
                StringTrim @ attributes,
                {
                    "" -> "StandardForm",
                    s_ /; StringMatchQ[ s, "form=" ~~ ("'" | "\"") ~~ ("StandardForm" | "TraditionalForm") ~~ ("'" | "\"") ] :>
                        StringTake[ s, { 7, -2 } ],
                    _ :> refuse[ "`1` has <`2``3`>. The only attribute of this tag is form='StandardForm' or form='TraditionalForm'.", tag, attributes ]
                }
            ],
            If[ StringMatchQ[ tag, "ToBoxes", IgnoreCase -> True ], "ToBoxes", "MakeBoxes" ]
        ],
        { failure_Failure :> Throw[ failure, $refused ], result_ :> original @ result[ "Boxes" ] }
    ];

evaluatedBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resultBoxes*)
resultBoxes // beginDefinition;

(* What the evaluator gives is written as it is if it runs in the user's kernel, where the model's code runs anyway.
   The result of a sandboxed evaluator is only released in this kernel, and written, if it is plain data, as what a
   model writes itself has to be (dataQ). *)
resultBoxes[ held: HoldComplete[ _ ], what_String ] := (
    If[ ! useSessionQ[ ] && ! dataQ @ held,
        refuse[ "`1`: the boxes of `2` are not written. The evaluator runs in a sandbox, and they are not only \
boxes and plain data: they have a TemplateBox, dynamic content, options that hold code, graphics or other \
expressions. Write a result that is only typeset (numbers, formulas, grids), \
or write the code as an Input cell for the user to evaluate.", what ]
    ];
    original @@ held
);

resultBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateToCells*)
evaluateToCells // beginDefinition;

(* What evaluate: true of the notebook tools does with the code of a cell (see evaluateCell): evaluates it like an
   input cell, in the kernel of the evaluator tool with the settings of the chat, and gives
   <| "Cells" -> the cells that a notebook gets, "Left" -> the styles of the cells that were left out |>, or a Failure
   if the evaluation was stopped or gave no cells.
   The cells of the user's session are written as they are, since the model's code runs there anyway. Those of a
   sandboxed evaluator follow the rule of resultBoxes: they are made as plain data where that is possible (a Message
   cell as its text, a Print cell without the InterpretationBox of SequenceForm, see $plainEvaluationCells), and only
   released in this kernel if they are plain data (dataQ). The others are left out, except an Output cell: then the
   outputs of the cell stay as they were, as for a result that is not plain data. *)

(* An empty cell gives no cells (the evaluator refuses empty code): *)
evaluateToCells[ code_String ] /; StringMatchQ[ code, WhitespaceCharacter... ] := <| "Cells" -> { }, "Left" -> { } |>;

evaluateToCells[ code_String ] := Catch[
    Module[ { sandboxed, result, held, data, left },
        sandboxed = ! useSessionQ[ ];
        result = Block[ { $plainEvaluationCells = sandboxed },
            WolframLanguageToolEvaluate[
                code,
                { "Cells", "Result", "String" },
                Sequence @@ Map[
                    # -> toolOptionValue[ "WolframLanguageEvaluator", # ] &,
                    { "Method", "AllowedReadPaths", "AllowedWritePaths", "AllowedExecutePaths" }
                ],
                "TimeConstraint"        -> toolOptionValue[ "WolframLanguageEvaluator", "EvaluationTimeConstraint" ],
                "Line"                  -> None,
                "AppendURIInstructions" -> False
            ]
        ];
        If[ ! MatchQ[ result, KeyValuePattern[ "Cells" -> _HoldCompleteForm ] ],
            refuse[ "`1` was not evaluated: the evaluator gave no cells." ]
        ];
        Replace[
            result[ "Result" ],
            (HoldCompleteForm[ Failure[ tag_String, _ ] ] | Failure[ tag_String, _ ]) /; MatchQ[ tag, $$stoppedTag ] :>
                refuse[
                    "`1` was stopped: `2`. What the evaluator gave: `3`",
                    Lookup[ $stoppedReasons, tag, "the evaluator is not available" ],
                    StringTake[ Replace[ result[ "String" ], Except[ _String ] -> "" ], UpTo[ 500 ] ]
                ]
        ];
        If[ ! sandboxed,
            <| "Cells" -> ReleaseHold @ result[ "Cells" ], "Left" -> { } |>,
            held = Extract[ result[ "Cells" ], Position[ result[ "Cells" ], _Cell, { 2 }, Heads -> False ], HoldComplete ];
            data = dataQ /@ held;
            left = Cases[ Pick[ held, data, False ], HoldComplete @ Cell[ _, style_String, ___ ] :> style ];
            If[ MemberQ[ left, "Output" ],
                refuse[ "`1`: the boxes of an output are not written. The evaluator runs in a sandbox, and they are \
not only boxes and plain data: they have a TemplateBox, dynamic content, options that hold code, graphics or other \
expressions. Write a result that is only typeset (numbers, formulas, grids), \
or write the code as an Input cell for the user to evaluate." ]
            ];
            <| "Cells" -> ReleaseHold @ Pick[ held, data ], "Left" -> left |>
        ]
    ],
    $refused
];

evaluateToCells // endDefinition;

(* The tags of the failures that stop an evaluation of the evaluator (WolframLanguageToolEvaluate), and what they
   mean *)
$stoppedReasons = <|
    "EvaluationTimeExceeded"   -> "it did not finish within the time limit of the evaluator",
    "MemoryConstraintExceeded" -> "it ran out of memory",
    "KernelQuit"               -> "the kernel quit"
|>;

$$stoppedTag = Alternatives[
    "EvaluationTimeExceeded", "MemoryConstraintExceeded", "KernelQuit",
    "NoSandboxKernel", "CloudEvaluatorUnavailable", "CloudEvaluatorRequestFailed"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*uriBoxes*)
uriBoxes // beginDefinition;

(* The boxes that a URI stands for in $attachments. Boxes that CellToString put there from a notebook are the user's
   own. Anything else is a value of the evaluator, which is typeset in this kernel and then follows the rule for
   results. *)

(* The code of a long <Iconize> tag is an icon outside of the tag too. It may never have been evaluated, and typesetting
   it could run it (a Manipulate) or show something else than the code (a Graphics): *)
uriBoxes[ uri_String ] /; heldCodeURIQ @ uri := Replace[
    attachment @ uri,
    HoldComplete[ expr_ ] :> original @ foldedCodeBoxes @ foldedCode[ Automatic, expr ]
];

uriBoxes[ uri_String ] := Replace[
    attachment @ uri,
    {
        HoldComplete[ RawBoxes[ StyleBox[ boxes_, "GraphicsRawBoxes" ] | boxes_ ] ] /; notebookURIQ @ uri :>
            original @ boxes,
        HoldComplete[ RawBoxes[ boxes_ ] ] :>
            resultBoxes[ HoldComplete @ boxes, "the URI " <> uriKey @ uri ],
        HoldComplete[ expr_ ] :>
            With[ { boxes = MakeBoxes[ expr, StandardForm ] }, resultBoxes[ HoldComplete @ boxes, "the URI " <> uriKey @ uri ] ]
    }
];

uriBoxes // endDefinition;


(* The expression that a URI stands for, for the code of an <Iconize> tag. For boxes (e.g. a graphic that was read from
   a notebook) it is what they are the boxes of. Reading boxes can run code (an InterpretationFunction), so the ones that
   uriBoxes refuses are refused here too. *)
uriExpression // beginDefinition;

uriExpression[ uri_String ] := Replace[
    attachment @ uri,
    held: HoldComplete[ RawBoxes[ boxes_ ] ] :> (
        uriBoxes @ uri;
        Replace[ Quiet @ ToExpression[ boxes, StandardForm, HoldComplete ], Except[ HoldComplete[ _ ] ] -> held ]
    )
];

uriExpression // endDefinition;


attachment // beginDefinition;

attachment[ uri_String ] := Lookup[
    $attachments,
    uriKey @ uri,
    refuse[ "`1` has the URI `2`, which is not available any more (URIs do not outlast the kernel session, and only \
the newest ones of a notebook are kept). Read the cell again, or evaluate the expression again.", uri ]
];

attachment // endDefinition;


uriKey // beginDefinition;
(* The label comes first, and can have text like this too: *)
uriKey[ uri_String ] := Last @ StringCases[ uri, "content-" ~~ WordCharacter.. ];
uriKey // endDefinition;


notebookURIQ // beginDefinition;
notebookURIQ[ uri_String ] := KeyExistsQ[ $notebookAttachments, uriKey @ uri ];
notebookURIQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $tagPieceRules;
    $codePieceRules;
    $textPieceRules;
    $textEscapes;
    $spaceAfter;
    $tokenTexts;
];

End[ ];
EndPackage[ ];
