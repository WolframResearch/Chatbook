(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Serialization`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ErrorUtils`" ];

(* The cell syntax of structured notebooks: notebooks made from a template that have the same sections every time, such as
   the definition notebook of a resource function (see "Structured Notebooks" in docs/cell-syntax.md).

   - A section that is one simple value (a string, a list of strings, checkboxes) is one block with a name, and not a
     header cell and a cell for each item:

         <cell id='Keywords' format='Strings'>
         torsion
         Smith normal form
         </cell>

     structuredSections finds the sections, sectionString writes one and sectionItems reads one.
   - Inline code is template input, as the Template Input button of the notebook's toolbar reads it (templateBoxes), or
     the code as it is if it has a "!" before it (literalBoxes).
   - What the template and the toolbar give every cell (options, tags, the buttons of a header) is not shown.

   What differs between the types of resource definition notebooks is data in $structuredNotebooks. $structuredNotebook is
   the entry of the notebook that is read or written, or None for any other notebook, for which nothing here applies. The
   notebook tools set it with the cell table of the notebook (withCellTable), also for the notebook context.
   Serialization.wl loads this file before the other files of the cell syntax. They share its private context. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$structuredNotebook = None;

(* Of a section with more checkboxes than this, only the checked ones are shown, unless the whole text is asked for *)
$maxCheckboxes = 60;

$templateFont = FontFamily -> "Source Sans Pro";

(* The types of structured notebooks, by the types of definitionNotebookType:
     "Sections"         the sections that are blocks, by their ids. Their item cells have a style of $$sectionItemStyle.
                          "Tag"      a tag of the header cell of the section (or of the only cell of one without a header)
                          "Format"   "String"      a text, which is one cell
                                     "Strings"     a plain text for each item cell
                                     "Links"       a web link for each item cell, as Markdown
                                     "Markdown"    a text with emphasis and web links for each item cell
                                     "Checkboxes"  the boxes of one cell. Which boxes there are is read from the notebook,
                                                   since it depends on the version of the template.
                          "NewItem"  a new item cell without its content. The section can't be empty if it has none.
     "Placeholders"     the texts of the template that stand where the author has not written anything yet
     "NewCells"         the options that a new cell of a style gets, as the toolbar gives them *)
$structuredNotebooks = <|
    "Function" -> <|
        "Sections" -> <|
            "Title"                   -> <| "Tag" -> "Title"                    , "Format" -> "String" |>,
            "Description"             -> <| "Tag" -> "Description"              , "Format" -> "String" |>,
            "ContributedBy"           -> <| "Tag" -> "Contributed By"           , "Format" -> "String"  , "NewItem" -> Cell[ "", "Text" ] |>,
            "Keywords"                -> <| "Tag" -> "Keywords"                 , "Format" -> "Strings" , "NewItem" -> Cell[ "", "Item" ] |>,
            "Categories"              -> <| "Tag" -> "Categories"               , "Format" -> "Checkboxes" |>,
            "RelatedSymbols"          -> <| "Tag" -> "Related Symbols"          , "Format" -> "Strings" , "NewItem" -> Cell[ BoxData[ "" ], "RelatedSymbol", $templateFont ] |>,
            "RelatedResourceObjects"  -> <| "Tag" -> "Related Resource Objects" , "Format" -> "Strings" , "NewItem" -> Cell[ "", "Item" ] |>,
            "SourceReferenceCitation" -> <| "Tag" -> "Source/Reference Citation", "Format" -> "Markdown", "NewItem" -> Cell[ "", "Text" ] |>,
            "Links"                   -> <| "Tag" -> "Links"                    , "Format" -> "Links"   , "NewItem" -> Cell[ "", "Item" ] |>,
            "WolframLanguageVersion"  -> <| "Tag" -> "Wolfram Language Version" , "Format" -> "String"  , "NewItem" -> Cell[ "", "Text" ] |>,
            "OperatingSystem"         -> <| "Tag" -> "Operating System"         , "Format" -> "Checkboxes" |>,
            "Environments"            -> <| "Tag" -> "Environments"             , "Format" -> "Checkboxes" |>,
            "CloudSupport"            -> <| "Tag" -> "Cloud Support"            , "Format" -> "Checkboxes" |>,
            "RequiredFeatures"        -> <| "Tag" -> "Required Features"        , "Format" -> "Checkboxes" |>
        |>,
        "Placeholders" -> {
            "MyFunction",
            "One-line description explaining the function's basic purpose",
            "MyFunction[] := xxxx",
            "``MyFunction[arg]``",
            "explanation of what use of the argument ``arg`` does.",
            "Additional information about usage and options.",
            "Text about the example:",
            "Text about additional examples expanding scope (and see other sections for options, applications, etc):",
            "MyFunction[x, y]",
            "MyFunction[x, y, z]",
            "Author Name",
            "keyword 1",
            "SymbolName (documented Wolfram Language symbol)",
            "Resource Name (resources from any Wolfram repository)",
            "Source, reference or citation information",
            "Link to other related material",
            "Additional information about limitations, issues, etc.",
            "Additional information for the reviewer."
        },
        "NewCells" -> <|
            "UsageInputs"   :> { $templateFont },
            "AuthorComment" :> { CellTags -> { "AuthorComment", "CommentCell" }, CellFrameLabels -> { { None, $commentLabel }, { None, None } } }
        |>
    |>
|>;

(* Who wrote a comment, and when *)
$commentLabel := Cell[
    BoxData @ TemplateBox[
        {
            StyleBox[
                ToString[ Replace[ $WolframID, Except[ _String ] -> "Author" ], InputForm ],
                ShowStringCharacters -> False,
                StripOnInput         -> False
            ],
            AbsoluteTime[ TimeZone -> 0 ]
        },
        "CommentCellLabelTemplate"
    ],
    Background -> None
];

(* Tags of the headers of a template: of its sections, and of the ones that only hold other sections *)
$$headerTag = "TemplateCellGroup" | "TemplateSection";

(* Styles of the item cells of a section. Any other cell in it, such as a comment, stays a cell of its own. *)
$$sectionItemStyle = "Item" | "Subitem" | "Text" | "ExampleText" | "Notes" | "RelatedSymbol";

(* What the tag of a cell does not show in a structured notebook *)
$$templateTag    = "DefaultContent" | "TabNext" | "ScrapeDefault" | "AuthorComment" | "ReviewerComment" | "CommentCell";
$$templateOption = CellEventActions | CellFrameLabels | DefaultNewCellStyle | FontFamily;

(* The first character of an argument's name in template input: a lowercase or a Greek letter *)
$argumentStart = "[a-z\\x{0391}-\\x{03A9}\\x{03B1}-\\x{03C9}]";

(* A name with a subscript in template input: x$1 *)
$$indexedName = RegularExpression[ "\\p{L}\\w*\\$\\w+" ];

(* A string, a long name (\[Rule]) or a name in inline code, as literalPieceQ looks for them *)
$$codeName = RegularExpression[ "\"(?:\\\\.|[^\"\\\\])*\"|\\\\\\[\\w+\\]|[\\p{L}$_][\\w$]*" ];

(* A styled name in a string, in linear syntax *)
$$styledName = RegularExpression[ "\\x{F7C1}\\x{F7C9}\\x{F7C8}StyleBox\\[\\\\?\"([^\"\\\\]*)\\\\?\",\\s*\\\\?\"T[IR]\\\\?\"\\]\\x{F7C0}" ];

(* The boxes in text that are read as template input: inline cells, arguments and links to the page of what they show *)
$$templateBox = Alternatives[
    Cell[ _BoxData, "InlineFormula" | "InlineCode", ___? OptionQ ],
    Cell[ _BoxData, ___? OptionQ ],
    StyleBox[ _String, "TI", ___? OptionQ ],
    ButtonBox[ name_String, OrderlessPatternSequence[ ButtonData -> uri_String, ___ ] ] /; uri === "paclet:ref/" <> name,
    TemplateBox[ { _, _String, ___ }, "RefLink", ___ ]
];

(* Characters that models write by a name, in blocks and in template input *)
$characterNames := $characterNames = {
    entity: ("&" ~~ ("#" | "") ~~ WordCharacter.. ~~ ";") :> importHTMLEntities @ entity,
    name: $$longName :> longNameCharacter @ name
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*structuredNotebook*)
structuredNotebook // beginDefinition;
structuredNotebook[ type_ ] := Lookup[ $structuredNotebooks, type, None ];
structuredNotebook // endDefinition;


structuredNotebookQ // beginDefinition;
structuredNotebookQ[ ] := AssociationQ @ $structuredNotebook;
structuredNotebookQ // endDefinition;


(* Whether a body is a text of the template that stands where the author has not written anything yet. The tags of a cell
   don't say so, since the cell keeps them when the author writes over the text. *)
placeholderQ // beginDefinition;

placeholderQ[ body_String ] := structuredNotebookQ[ ] && MemberQ[
    $structuredNotebook[ "Placeholders" ],
    StringReplace[ StringTrim @ StringDelete[ body, $$selectionMarker ], "\[CloseCurlyQuote]" -> "'" ]
];

placeholderQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Finding Sections*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*structuredSections*)
structuredSections // beginDefinition;

(* The sections that are blocks among the cells of a notebook, which are given by their styles and tags in their order:
     { <| "ID" -> name, "Format" -> format, "NewItem" -> cell, "Header" -> i | None, "Cells" -> { i, ... } |>, ... }
   with the positions of the header and of the item cells. A section that the notebook has twice is only a block the first
   time. *)
structuredSections[ styles_List, tags_List ] /; structuredNotebookQ[ ] := DeleteDuplicatesBy[
    Flatten @ MapIndexed[
        Function[ { cellTags, i }, structuredSection[ #, First @ i, styles, tags ] & /@ sectionNames @ cellTags ],
        tags
    ],
    Lookup[ "ID" ]
];

structuredSections[ _List, _List ] := { };

structuredSections // endDefinition;


(* The section that starts at a cell with these tags (a list of one id or none). The cell of the checkboxes has the tag of
   its section too, but not one of the template's own. *)
sectionNames // beginDefinition;

sectionNames[ tags_List ] /; IntersectingQ[ tags, { "TemplateCellGroup", "TemplateCell" } ] :=
    Keys @ Select[ $structuredNotebook[ "Sections" ], MemberQ[ tags, #[ "Tag" ] ] & ];

sectionNames[ _ ] := { };

sectionNames // endDefinition;


(* A section goes on to the next heading. Older notebooks have an item for each category and no checkboxes, which is a
   section of strings. *)
structuredSection // beginDefinition;

structuredSection[ id_String, i_Integer, styles_List, tags_List ] := Module[ { section, range, items, boxes },
    section = <| "ID" -> id, KeyDrop[ $structuredNotebook[ "Sections", id ], "Tag" ] |>;
    If[ MemberQ[ tags[[ i ]], "TemplateCell" ], Return[ <| section, "Header" -> None, "Cells" -> { i } |>, Module ] ];
    range = Range[ i + 1, i + LengthWhile[ Range[ i + 1, Length @ styles ], ! headingQ[ styles[[ # ]], tags[[ # ]] ] & ] ];
    items = Select[ range, MatchQ[ styles[[ # ]], $$sectionItemStyle ] & ];
    boxes = Select[ range, styles[[ # ]] === "Output" & ];
    Which[
        section[ "Format" ] =!= "Checkboxes", <| section, "Header" -> i, "Cells" -> items |>,
        boxes =!= { }, <| section, "Header" -> i, "Cells" -> { First @ boxes } |>,
        True, <| section, "Format" -> "Strings", "NewItem" -> Cell[ "", "Item" ], "Header" -> i, "Cells" -> items |>
    ]
];

structuredSection // endDefinition;


headingQ // beginDefinition;
headingQ[ style_, tags_List ] := MatchQ[ style, $$headingStyle ] || MemberQ[ tags, $$headerTag ];
headingQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*joinSections*)
joinSections // beginDefinition;

(* A list that has an element for each cell, with one element for each section, in the place of its first cell. f makes it
   of the section, the element of its header (None if it has none) and those of its item cells. *)
joinSections[ elements_List, sections_List, f_ ] := With[
    { cells = Join[ Cases[ { #[ "Header" ] }, _Integer ], #[ "Cells" ] ] & /@ sections },
    Delete[
        ReplacePart[
            elements,
            MapThread[
                First @ #2 -> f[ #1, If[ #1[ "Header" ] === None, None, elements[[ #1[ "Header" ] ]] ], elements[[ #1[ "Cells" ] ]] ] &,
                { sections, cells }
            ]
        ],
        List /@ Flatten[ Rest /@ cells ]
    ]
];

joinSections // endDefinition;


(* The style that says what a cell is (mainStyle) and the tags of the cell *)
cellStyleAndTags // beginDefinition;

cellStyleAndTags[ Cell[ _, args___ ] ] :=
    { mainStyle @ Cases[ { args }, _String ], Flatten @ { FirstCase[ { args }, (CellTags -> tags_) :> tags, { } ] } };

cellStyleAndTags // endDefinition;


(* The first of the styles of a cell. The toolbar marks a cell as a comment or as excluded with a second style, and the
   repository leaves out such a cell, so it is no item of a section. *)
mainStyle // beginDefinition;
mainStyle[ styles_List ] := FirstCase[ styles, "Excluded" | "Comment" | "AuthorComment" | "ReviewerComment", First[ styles, None ] ];
mainStyle // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing a Section as Text*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sectionString*)
sectionString // beginDefinition;

(* The block of a section with the item cells that are given. A long list of checkboxes is cut unless all is True. *)
sectionString[ section_Association, cells: { ___Cell }, all: True | False ] := Module[ { boxes, shown, lines, body },
    boxes = If[ section[ "Format" ] === "Checkboxes", checkboxes @ cells, { } ];
    shown = If[ ! all && Length @ boxes > $maxCheckboxes, Select[ boxes, #[ "Checked" ] & ], boxes ];
    lines = If[ section[ "Format" ] === "Checkboxes", checkboxLine /@ shown, sectionLines[ section, cells ] ];
    body  = StringRiffle[ Append[ lines, If[ shown === boxes, Nothing, $moreCheckboxes ] ], "\n" ];
    StringJoin[
        "<cell id='", section[ "ID" ], "' format='", section[ "Format" ], "'",
        If[ placeholderQ @ body, " placeholder='true'", "" ],
        If[ shown === boxes, "", " truncated='true'" ],
        ">\n", body, "\n</cell>"
    ]
];

sectionString // endDefinition;

$moreCheckboxes = "(The other boxes are not checked. ReadCells with full: true shows them.)";


(* What a section holds in one line, for an outline and for the result of a change *)
sectionSummary // beginDefinition;

sectionSummary[ section_Association, cells: { ___Cell } ] := With[
    {
        lines = If[ section[ "Format" ] === "Checkboxes",
            #[ "Label" ] & /@ Select[ checkboxes @ cells, #[ "Checked" ] & ],
            sectionLines[ section, cells ]
        ]
    },
    StringJoin[
        If[ section[ "Format" ] === "Checkboxes", "checked: ", "" ],
        If[ placeholderQ @ StringRiffle[ lines, "\n" ], "(placeholder) ", "" ],
        If[ lines === { }, "(none)", StringRiffle[ lines, " | " ] ]
    ]
];

sectionSummary // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sectionLines*)
sectionLines // beginDefinition;
sectionLines[ section_Association, cells_List ] := Flatten[ sectionLine[ section[ "Format" ], # ] & /@ cells ];
sectionLines // endDefinition;


(* An item cell as a line. Only a "String" can have line breaks. *)
sectionLine // beginDefinition;
sectionLine[ "String", cell_ ] := textLines @ longNames @ plainText @ cell;
sectionLine[ "Strings", cell_ ] := oneLine @ longNames @ plainText @ cell;
sectionLine[ "Links" | "Markdown", cell_ ] := oneLine @ Block[ { $structuredNotebook = None, $cellOriginals = None }, exactBody @ cell ];
sectionLine // endDefinition;


oneLine // beginDefinition;
oneLine[ text_String ] := StringRiffle[ textLines @ text, " " ];
oneLine // endDefinition;


textLines // beginDefinition;
textLines[ text_String ] := DeleteCases[ StringTrim /@ StringSplit[ text, "\n" ], "" ];
textLines // endDefinition;


(* The text of boxes without its formatting *)
plainText // beginDefinition;
plainText[ text_String ] := text;
plainText[ list_List ] := StringJoin[ plainText /@ list ];
plainText[ (Cell | TextData | BoxData | RowBox | StyleBox | ButtonBox | TagBox | FormBox | Verbatim | original)[ content_, ___ ] ] := plainText @ content;
plainText[ TemplateBox[ { label_, ___ }, ___ ] ] := plainText @ label;
plainText[ _ ] := "";
plainText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*checkboxes*)
checkboxes // beginDefinition;

(* The boxes of a section's cell (none if the user excluded the cell from chats) in their order: { <| "Value", "Label",
   "Checked" |>, ... }. A box is checked if its state is its value. The value can be another text than the label beside the
   box ("MacOSX" for Mac), or no text (True). A cell that shows a change has the boxes from before it in an option
   (CellDiff), so only the content counts. *)
checkboxes[ cells_List ] := Cases[
    First /@ cells,
    TemplateBox[ { CheckboxBox[ state_, { False, value_ }, ___ ], _, label_, ___ }, ___ ] :>
        <| "Value" -> value, "Label" -> StringTrim[ plainText @ label, "\"" ], "Checked" -> state === value |>,
    Infinity
];

checkboxes // endDefinition;


checkboxLine // beginDefinition;
checkboxLine[ box_Association ] := If[ box[ "Checked" ], "[x] ", "[ ] " ] <> box[ "Label" ];
checkboxLine // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reading the Text of a Section*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sectionItems*)
sectionItems // beginDefinition;

(* The item cells that a section has after a block with the text is written: { { i | None, Cell[ ... ] }, ... }, each with the
   position of the cell that it is or that it replaces (None for a new cell). "Cells" of the section are its item cells
   now, and "Seen" says whether the model has seen them.
   The text is the whole section, or only changes, which are lines that start with "+" or "-" (see newLines). A line that
   stays keeps its cell as it is. *)
sectionItems[ section: KeyValuePattern[ "Format" -> "Checkboxes" ], text_String ] :=
    { { 1, checkedCell[ First[ section[ "Cells" ], Cell[ "" ] ], blockLines @ text ] } };

sectionItems[ section_Association, text_String ] := Module[ { cells, lines, old, new },
    cells = section[ "Cells" ];
    lines = blockLines @ text;
    old   = StringReplace[ sectionLines[ section, cells ], name: $$longName :> longNameCharacter @ name ];
    If[ lines === old, Return[ MapIndexed[ { First @ #2, #1 } &, cells ], Module ] ];
    new   = newLines[ section, old, signedLine[ section[ "Format" ], # ] & /@ lines ];
    If[ section[ "Format" ] === "String",
        changedItems[ section, Range @ Length @ cells, oneText[ section, new ] ],
        alignedItems[ section, old, new ]
    ]
];

sectionItems // endDefinition;


blockLines // beginDefinition;

blockLines[ text_String ] := With[ { body = StringReplace[ StringDelete[ text, $$selectionMarker ], $characterNames ] },
    requireInertText[ body, $$linearSyntaxInText ];
    textLines @ body
];

blockLines // endDefinition;


(* A line of a block as { sign, text }, where the sign of a change is "+" or "-", with or without a space after it. Models
   write bullets, and names as code and as links here too. *)
signedLine // beginDefinition;

signedLine[ "Strings", line_String ] := MapAt[
    StringTrim[
        StringReplace[ #, StartOfString ~~ link: $$markdownLink ~~ EndOfString :> First @ StringSplit[ StringDrop[ link, 1 ], "](" ] ],
        "`"..
    ] &,
    signedLine[ None, line ],
    2
];

signedLine[ _, line_String ] :=
    First @ StringCases[ line, RegularExpression[ "\\A([+-]?)\\s*(?:\\*\\s+|\\x{2022}\\s*)?(.*)\\z" ] :> { "$1", "$2" } ];

signedLine // endDefinition;


(* The lines of a "String" as one text (none for an empty one). Only an item cell takes line breaks. *)
oneText // beginDefinition;
oneText[ KeyValuePattern[ "NewItem" -> _ ], { } ] := { };
oneText[ KeyValuePattern[ "NewItem" -> _ ], lines_List ] := { StringRiffle[ lines, "\n" ] };
oneText[ _, { } ] := refuse[ "`1` can't be empty. Write its text." ];
oneText[ _, lines_List ] := { StringRiffle[ lines, " " ] };
oneText // endDefinition;


(* The items of a list whose lines change from old to new: a line of both keeps its cell, and the lines between two such
   lines take the place of the cells that are there now *)
alignedItems // beginDefinition;

alignedItems[ section_Association, old_List, new_List ] := Module[ { i = 0 },
    Join @@ Replace[
        SequenceAlignment[ old, new ],
        {
            { removed_List, added_List } :> With[ { positions = i + Range @ Length @ removed },
                i += Length @ removed;
                changedItems[ section, positions, added ]
            ],
            same_List :> ({ ++i, section[ "Cells" ][[ i ]] } & /@ same)
        },
        { 1 }
    ]
];

alignedItems // endDefinition;


(* New lines in the place of the cells at some positions: a line for each cell as far as there are cells *)
changedItems // beginDefinition;

changedItems[ section_Association, positions_List, lines_List ] := MapThread[
    Function[ { i, line },
        { i, withContent[ If[ i === None, section[ "NewItem" ], section[ "Cells" ][[ i ]] ], itemContent[ section[ "Format" ], line ] ] }
    ],
    { PadRight[ positions, Length @ lines, None ], lines }
];

changedItems // endDefinition;


(* Content that is a string is boxes in a cell of boxes (the names of related symbols) *)
withContent // beginDefinition;
withContent[ Cell[ _BoxData, args___ ], text_String ] := Cell[ BoxData @ text, args ];
withContent[ Cell[ _, args___ ], content_ ] := Cell[ content, args ];
withContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*newLines*)
newLines // beginDefinition;

(* The lines of a section after the lines of a block, as signedLine gives them, are applied to it. There is nothing to
   remove from a section that is empty (also if it has an item without a text) or a placeholder: a "-" is a bullet there,
   or removes the placeholder. *)
newLines[ _, old_List, lines_List ] /; MatchQ[ old, { ""... } ] || placeholderQ @ StringRiffle[ old, "\n" ] :=
    DeleteCases[ lines, { "-", _? placeholderQ } ][[ All, 2 ]];

newLines[ section_, old_List, lines: { { "", _ }... } ] := (
    If[ ! TrueQ @ section[ "Seen" ],
        refuse[ "`1` has not been shown in this chat, or not with all the lines that it has now, so its lines are not \
replaced. Read it with ReadCells first, or write only changes: lines that start with \"+ \" (new) and \"- \" (removed)." ]
    ];
    lines[[ All, 2 ]]
);

(* Only changes. A line without a sign is a line of the section, as in a diff. A new line goes after the line that is
   before it in the block, or to the end. *)
newLines[ _, old_List, lines_List ] := Module[ { new = old, place = Length @ old },
    Scan[
        Apply @ Function[ { sign, text },
            Which[
                sign === "+",
                    If[ ! MemberQ[ new, text ], new = Insert[ new, text, ++place ] ],
                ! MemberQ[ new, text ],
                    refuse[
                        "`1` has no line \"`2`\". Write all of its lines without bullets, or only changes: lines that \
start with \"+ \" (new) and \"- \" (removed). Its lines are: `3`.",
                        quoted @ text,
                        StringRiffle[ quoted /@ old, " | " ]
                    ],
                True,
                    place = First @ FirstPosition[ new, text ];
                    If[ sign === "-", new = Delete[ new, place-- ] ]
            ]
        ],
        lines
    ];
    new
];

newLines // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*itemContent*)
itemContent // beginDefinition;

itemContent[ "String", text_String ] := StringReplace[ text, RegularExpression[ "(`+)([^`]+)\\1" ] -> "$2" ];

itemContent[ "Strings", line_String ] := line;

itemContent[ "Links", line_String ] := Replace[
    sectionText @ line,
    {
        TextData @ { ButtonBox[ label_, BaseStyle -> "Hyperlink", options___ ] } :>
            TextData @ ButtonBox[ plainText @ label, BaseStyle -> "Hyperlink", options ],
        url_String /; StringMatchQ[ url, "http" ~~ ("s" | "") ~~ "://" ~~ Except[ WhitespaceCharacter ].. ] :>
            TextData @ ButtonBox[ url, BaseStyle -> "Hyperlink", ButtonData -> { URL @ url, None }, ButtonNote -> url ],
        _ :> refuse[ "`1` has a line that is not one web link: \"`2`\". Write each link on its own line, as [label](https://...).", quoted @ line ]
    }
];

itemContent[ "Markdown", line_String ] := Replace[
    sectionText @ line,
    content_ /; ! FreeQ[ content, _Cell | (BaseStyle -> "Link") ] :> refuse[
        "`1` has code, math or a documentation link in a line, which it does not take: \"`2`\". Write plain text, bold, \
italics and web links.",
        quoted @ line
    ]
];

itemContent // endDefinition;


(* A line is read without what reading recorded for other cells: the same link can have other boxes there. *)
sectionText // beginDefinition;

sectionText[ line_String ] :=
    Block[ { $structuredNotebook = None, $originals = <| |>, $sharedOriginals = None },
        textContent[ line, None, { "Text" } ]
    ];

sectionText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*checkedCell*)
checkedCell // beginDefinition;

(* A cell with the checkboxes set that the lines name by their labels or values. The other boxes stay as they are. A line
   with a box says what the box is then, and a sign before it says nothing: "- [x] name" is how Markdown writes a checked
   box, and also a removed line of a diff, which is why the lines with a "-" come first. *)
checkedCell[ cell: Cell[ content_, args___ ], lines_List ] := With[ { boxes = checkboxes @ { cell } },
    Cell[ #, args ] & @ Fold[
        (* the values go into the rule, since the boxes can be held (in a DynamicModuleBox) *)
        Function[ { current, change },
            With[ { value = First @ change, state = If[ Last @ change, First @ change, False ] },
                current /. CheckboxBox[ _, { False, value }, options___ ] :> CheckboxBox[ state, { False, value }, options ]
            ]
        ],
        content,
        checkboxChange[ boxes, # ] & /@ SortBy[ DeleteCases[ lines, $moreCheckboxes ], { ! StringStartsQ[ #, "-" ] & } ]
    ]
];

checkedCell // endDefinition;


(* { value of the box, whether it is checked } for a line: "[x] name" or "[ ] name", and also "+ name" or "- name" *)
checkboxChange // beginDefinition;

checkboxChange[ boxes_List, line_String ] := Replace[
    First @ StringCases[
        line,
        RegularExpression[ "\\A([-+*]?)\\s*(\\[\\s*[xX\\x{2713}\\x{2714}]?\\s*\\])?\\s*`*(.*?)`*\\z" ] :> { "$1", "$2", "$3" }
    ],
    {
        { "" | "*", "", name_ } :>
            refuse[ "`1` has a line without a checkbox: \"`2`\". Write [x] `2` to check it or [ ] `2` to uncheck it.", quoted @ name ],
        { sign_, "", name_ } :> { checkboxValue[ boxes, name ], sign === "+" },
        { _, box_, name_ } :> { checkboxValue[ boxes, name ], ! StringMatchQ[ box, "[" ~~ WhitespaceCharacter... ~~ "]" ] }
    }
];

checkboxChange // endDefinition;


checkboxValue // beginDefinition;

checkboxValue[ boxes_List, name_String ] := Lookup[
    SelectFirst[ boxes, MemberQ[ ToLowerCase @ { #[ "Label" ], ToString @ #[ "Value" ] }, ToLowerCase @ name ] &, <| |> ],
    "Value",
    refuse[ "`1` has no checkbox \"`2`\". Its boxes are: `3`.", quoted @ name, StringRiffle[ #[ "Label" ] & /@ boxes, " | " ] ]
];

checkboxValue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cell Tags*)

(* The header of a section as its cell tag shows it: its style and its text. It is locked, and the rest of it (tags, the
   help button) belongs to the template. Any other cell is as it is. *)
withoutHeaderParts // beginDefinition;

withoutHeaderParts[ cell: Cell[ content_, args___ ] ] /; structuredNotebookQ[ ] && MemberQ[ Last @ cellStyleAndTags @ cell, $$headerTag ] :=
    Cell[ Replace[ content, TextData[ items_List ] :> TextData @ DeleteCases[ items, _Cell ] ], Sequence @@ Cases[ { args }, _String ] ];

withoutHeaderParts[ cell_Cell ] := cell;

withoutHeaderParts // endDefinition;


(* The options of a cell without the ones that the template and the toolbar give it *)
withoutTemplateOptions // beginDefinition;

withoutTemplateOptions[ options_List ] /; structuredNotebookQ[ ] := Replace[
    DeleteCases[ options, _[ $$templateOption, _ ] | (TaggingRules -> { }) ],
    (CellTags -> tags_) :> Replace[ DeleteCases[ Flatten @ { tags }, $$templateTag ], { { } -> Nothing, kept_ :> (CellTags -> kept) } ],
    { 1 }
];

withoutTemplateOptions[ options_List ] := options;

withoutTemplateOptions // endDefinition;


(* The options of a new cell with the ones that the toolbar gives a cell of the style *)
newCellOptions // beginDefinition;

newCellOptions[ styles_List, options_List ] /; structuredNotebookQ[ ] :=
    DeleteDuplicatesBy[ Flatten @ { options, Lookup[ $structuredNotebook[ "NewCells" ], styles, { } ] }, First ];

newCellOptions[ _List, options_List ] := options;

newCellOptions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Template Input*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*templatePiece*)
templatePiece // beginDefinition;

(* The inline code that stands for boxes, as template input, or None if they are more than that (a power, a grid). The
   boxes are recorded for it, as for any other piece of a body. If a cell has the same code for boxes of different forms
   (a link of an older notebook, and one that the toolbar makes), the first ones stand for all of them. *)
templatePiece[ boxes_ ] := Module[ { tokens, code, text },
    tokens = Catch[ templateTokens @ boxes, $noTemplate ];
    code   = If[ tokens === None, "", Block[ { $cellOriginals = None }, exactCode @ tokens ] ];
    text   = If[ literalPieceQ[ boxes, tokens, code ], "!", "" ] <> "``" <> code <> "``";
    Which[
        ! inlineCodeQ @ code, None,
        KeyExistsQ[ $cellPieces, text ], text,
        True, recordedMarkdown[ text, boxes ]
    ]
];

templatePiece // endDefinition;


(* Whether an inline cell has code without formatting, which template input would give it: some name or string in the code
   is more than a token then. A usage cell, which comes without a style here, does not count: the template's own usage has
   no formatting. *)
literalPieceQ // beginDefinition;
literalPieceQ[ Cell[ BoxData[ tokens_, ___ ], _String, ___ ], tokens_, code_String ] := AnyTrue[ StringCases[ code, $$codeName ], templateToken @ # =!= # & ];
literalPieceQ[ _, _, _String ] := False;
literalPieceQ // endDefinition;


(* Boxes without what template input makes of the names in them. An italic name that is not one for template input
   (an uppercase one) is not told from any other. *)
templateTokens // beginDefinition;
templateTokens[ StyleBox[ "\[Ellipsis]", "TR", ___ ] ] := "$$";
templateTokens[ token_String ] := StringReplace[ token, $$styledName :> "$1" ];
templateTokens[ RowBox[ items_List ] ] := RowBox[ templateTokens /@ items ];
templateTokens[ StyleBox[ boxes_, ___ ] | TagBox[ boxes_, _MouseAppearanceTag, ___ ] | Cell[ BoxData[ boxes_, ___ ], ___ ] ] := templateTokens @ boxes;
templateTokens[ TemplateBox[ { label_, _String, ___ }, "RefLink", ___ ] ] := templateTokens @ label;

templateTokens[ ButtonBox[ label_, OrderlessPatternSequence[ ButtonData -> uri_String, ___ ] ] ] /; StringStartsQ[ uri, "paclet:ref/" ] :=
    templateTokens @ label;

templateTokens[ SubscriptBox[ base_, index_ ] ] := With[ { parts = templateTokens /@ { base, index } },
    StringRiffle[ parts, "$" ] /; AllTrue[ parts, StringQ ] && StringMatchQ[ StringRiffle[ parts, "$" ], $$indexedName ]
];

templateTokens[ _ ] := Throw[ None, $noTemplate ];
templateTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*templateCell*)
templateCell // beginDefinition;

(* Inline code as the inline cell that the Template Input button of the notebook's toolbar makes. It is made of tokens and
   not of the model's boxes, so it is not checked as those are (see original). *)
templateCell[ code_String ] := original @ Cell[ BoxData @ templateBoxes @ code, "InlineFormula", $templateFont ];

templateCell // endDefinition;


(* Inline code with a "!" before it: the same cell with the code as it is *)
literalCell // beginDefinition;
literalCell[ code_String ] := original @ Cell[ BoxData @ literalBoxes @ code, "InlineFormula", $templateFont ];
literalCell // endDefinition;


templateBoxes // beginDefinition;

(* The boxes of template input:
   - A name that starts with a lowercase or a Greek letter is an argument. So is one in a string ("name"), unless it has a
     backslash, which $$styledName does not read.
   - x$1 is a name with a subscript, and $$ an ellipsis between arguments.
   - The name of a system symbol is a link to its page.
   This does not call DefinitionNotebookClient`StringTemplateInput, whose rules these are, since that searches the
   documentation for strings and unknown names. This takes seconds and gives wrong links ("Function" is linked to
   ref/netencoder/Function). *)
templateBoxes[ code_String ] := literalBoxes @ code /. token_String :> templateToken @ token;
templateBoxes // endDefinition;


(* The boxes of the code as it is, without the spaces that were typed *)
literalBoxes // beginDefinition;

literalBoxes[ code_String ] := With[
    {
        text = StringReplace[ StringReplace[ code, $characterNames ], "\[OpenCurlyDoubleQuote]" | "\[CloseCurlyDoubleQuote]" -> "\"" ]
    },
    requireInertText[ text, $$linearSyntax ];
    DeleteCases[ codeTokens[ { text }, { } ], _String? spaceQ, Infinity ]
];

literalBoxes // endDefinition;


templateToken // beginDefinition;
templateToken[ "$$" ] := StyleBox[ "\[Ellipsis]", "TR" ];
templateToken[ token_String ] /; StringMatchQ[ token, RegularExpression[ $argumentStart <> ".*" ] | $$indexedName ] := argumentBoxes @ token;
templateToken[ token_String ] /; linkedSymbolQ @ token := templateLink[ token, "paclet:ref/" <> token ];

templateToken[ token_String ] /; StringMatchQ[ token, RegularExpression[ "\"" <> $argumentStart <> "[^\"\\\\]*\"" ] ] :=
    "\"" <> linearSyntax @ argumentBoxes @ StringTake[ token, { 2, -2 } ] <> "\"";

templateToken[ token_String ] := token;
templateToken // endDefinition;


(* Known gap: about 950 of the 7940 names of System` have no page (GridBoxOptions), and get a link that leads nowhere *)
linkedSymbolQ // beginDefinition;
linkedSymbolQ[ name_String ] := StringMatchQ[ name, RegularExpression[ "\\$?[A-Z][A-Za-z0-9]*" ] ] && NameQ[ "System`" <> name ];
linkedSymbolQ // endDefinition;


templateLink // beginDefinition;

templateLink[ label_String, uri_String ] := TagBox[
    ButtonBox[
        StyleBox[ label, "SymbolsRefLink", ShowStringCharacters -> True, $templateFont ],
        BaseStyle -> Dynamic @ FEPrivate`If[
            CurrentValue[ "MouseOver" ],
            { "Link", FontColor -> RGBColor[ 0.8549, 0.39608, 0.1451 ] },
            { "Link" }
        ],
        ButtonData     -> uri,
        ContentPadding -> False
    ],
    MouseAppearanceTag[ "LinkHand" ]
];

templateLink // endDefinition;


argumentBoxes // beginDefinition;

argumentBoxes[ name_String ] := Replace[
    StringSplit[ name, "$", 2 ],
    { { base_, index: Except[ "" ] } :> SubscriptBox[ argumentStyle @ base, argumentStyle @ index ], _ :> argumentStyle @ name }
];

argumentBoxes // endDefinition;


(* Arguments are italic, numbers and Greek letters upright *)
argumentStyle // beginDefinition;
argumentStyle[ name_String ] := StyleBox[ name, If[ StringMatchQ[ name, RegularExpression[ "\\d+|[^\\x00-\\x7F]+" ] ], "TR", "TI" ] ];
argumentStyle // endDefinition;


linearSyntax // beginDefinition;
linearSyntax[ boxes_ ] := "\!\(\*" <> ToString[ boxes, InputForm ] <> "\)";
linearSyntax // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*templateLinkCell*)
templateLinkCell // beginDefinition;

(* A link to a page of the documentation. It is a cell of its own: the front end tests whether the mouse is over the cell
   that a link is in, so otherwise every link of a text would look as if it was under the mouse. *)
templateLinkCell[ label_String, uri_String ] := With[ { text = StringTrim[ plainText @ linkLabel @ label, "`".. ] },
    Which[
        uri === "paclet:ref/" <> text,
            templateCell @ text,
        StringStartsQ[ uri, "paclet:ref/" ],
            original @ Cell[ BoxData @ templateLink[ text, uri ], "InlineFormula", $templateFont ],
        True,
            Cell @ TextData @ ButtonBox[ text, BaseStyle -> "Link", ButtonData -> uri ]
    ]
];

templateLinkCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tables*)

(* The tables of a function's notes (TableNotes cells) are grids of text cells without a header. Their text is a line for
   each row: "| ``Method`` | ``Automatic`` | the method to use |". The first column can have icons, which is an entry
   without a text. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*tableNotesText*)
tableNotesText // beginDefinition;
tableNotesText[ rows_List ] := StringRiffle[ "| " <> StringRiffle[ tableEntryText /@ #, " | " ] <> " |" & /@ rows, "\n" ];
tableNotesText // endDefinition;


tableEntryText // beginDefinition;
tableEntryText[ "" | Cell[ _, "TableRowIcon", ___ ] ] := "";
tableEntryText[ Cell[ TextData[ items_, ___ ] | items_String, ___ ] ] := oneLine @ exactText @ Flatten @ { items };
tableEntryText[ cell_Cell ] := oneLine @ exactText @ { cell };
tableEntryText[ boxes_ ] := oneLine @ exactText @ { Cell @ BoxData @ boxes };
tableEntryText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*tableNotesBoxes*)
tableNotesBoxes // beginDefinition;

(* The grid keeps its options. A line of dashes is left out, and so is the header above it, for which there is no place: a
   line without code, strings and numbers. *)
tableNotesBoxes[ body_String, old_ ] := Module[ { lines, rows },
    lines = Replace[
        textLines @ body,
        { header_String /; StringFreeQ[ header, "`" | "\"" | DigitCharacter ], dashes_? tableDashesQ, rest___ } :> { dashes, rest }
    ];
    rows = tableNotesRow /@ DeleteCases[ lines, _? tableDashesQ ];
    GridBox[
        PadRight[ rows, Automatic, Cell[ "", "TableText" ] ],
        Sequence @@ Replace[ old, { Cell[ BoxData[ GridBox[ _, options___ ], ___ ], ___ ] :> { options }, _ :> { } } ]
    ]
];

tableNotesBoxes // endDefinition;


tableDashesQ // beginDefinition;
tableDashesQ[ line_String ] := StringMatchQ[ line, RegularExpression[ "\\|?(?:\\s*+:?-++:?\\s*+\\|?)+" ] ];
tableDashesQ // endDefinition;


tableNotesRow // beginDefinition;

tableNotesRow[ line_String ] := MapIndexed[
    If[ #1 === "" && #2 === { 1 },
        Cell[ "      ", "TableRowIcon" ],
        Cell[ textContent[ #1, None, { "TableText" } ], "TableText" ]
    ] &,
    StringTrim /@ StringJoin /@ SequenceSplit[
        StringSplit[
            (* white space at the ends, so that an entry without a text there is one: *)
            " " <> StringDelete[ line, RegularExpression[ "\\A\\||(?<!\\\\)\\|\\z" ] ] <> " ",
            { code: $$tableInlineCode :> StringReplace[ code, "\\|" -> "|" ], code: $$tableCode :> code, "|" -> $tableBar }
        ],
        { $tableBar }
    ]
];

tableNotesRow // endDefinition;

(* Where a bar does not end an entry. Markdown wants it escaped in inline code too, where the backslash is not code. *)
$$tableInlineCode = RegularExpression[ "``.+?``|`[^`]+`" ];
$$tableCode       = RegularExpression[ "\\\\\\||\\$\\$.+?\\$\\$|<RawBoxes>.*?</RawBoxes>" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
