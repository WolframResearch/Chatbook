<|
    "BasePrompt"       -> { ParentList, "AgentOnePersona", "WolframLanguageStyle" },
    "Hidden"           -> True,
    "PromptGenerators" -> { "RelatedDocumentationList", "RelatedWolframAlphaResults" },
    "Skills"           -> { "resource-function-authoring", ParentList },
    "Tools"            -> {
        "WolframLanguageEvaluator",
        "DocumentationSearcher",
        "DocumentationLookup",
        "WolframAlpha",
        ParentList
    }
|>