# PSScriptAnalyzer envelope for PromptKit OS (#848).
#
# The CI gate (scripts/lint-powershell.ps1, invoked from the
# windows-code-d shard) imports a pinned PSScriptAnalyzer 1.23.0 and runs
# ONLY the rules below over every tracked *.ps1 file. The include list is
# deliberately small: each rule here is a correctness or credential-handling
# rule that the repository satisfies today, so any new finding is a real
# regression rather than baseline noise.
#
# Style and structural rules are NOT gated yet. Their current baseline at
# 67d83e2 (PSScriptAnalyzer 1.23.0, Severity Warning,Error, 76 tracked
# scripts) is recorded here so the gap is visible instead of implied:
#   695 PSAvoidUsingWriteHost      - CLI scripts write user-facing progress to
#                                   the host on purpose; suppressing this would
#                                   mean rewriting every script's output model.
#   110 PSUseApprovedVerbs         - verb vocabulary is a repo-wide convention.
#    58 PSUseSingularNouns         - same.
#    37 PSUseBOMForUnicodeEncodedFile - files are deliberately UTF-8 without BOM.
#    25 PSUseShouldProcessForStateChangingFunctions - these are test harnesses,
#                                   not cmdlets with -WhatIf contracts.
#    24 PSAvoidAssignmentToAutomaticVariable,
#    19 PSUseDeclaredVarsMoreThanAssignments,
#    14 PSAvoidUsingEmptyCatchBlock,
#     5 PSPossibleIncorrectComparisonWithNull,
#     3 PSReviewUnusedParameter     - deferred; #848 only fixes the two rules
#                                   the envelope now enforces.
#
# Adopting any of those rules means clearing its baseline first, then moving
# the rule into IncludeRules here with the finding count re-derived at that
# commit. Do not add a rule to IncludeRules while it still reports findings.
@{
    Severity = @('Error', 'Warning')
    IncludeRules = @(
        'PSAvoidUsingInvokeExpression',
        'PSAvoidUsingPlainTextForPassword',
        'PSAvoidUsingConvertToSecureStringWithPlainText',
        'PSAvoidUsingUsernameAndPasswordParams',
        'PSAvoidUsingBrokenHashAlgorithms',
        'PSPossibleIncorrectComparisonWithNull',
        'PSAvoidGlobalVars',
        'PSAvoidUsingComputerNameHardcoded'
    )
    ExcludeRules = @()
}
