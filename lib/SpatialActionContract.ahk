#Requires AutoHotkey v2.0

; Shared, input-agnostic state contract for every action that selects a tower
; and/or a map destination. Roblox adapters may observe state in different
; ways, but neither the normal macro nor Sandbox Replay can skip these phases
; or turn the absence of an error into success.

SpatialActionBegin(kind, label, sourceId := "", targetId := "") {
    supportedKinds := Map(
        "move-target", true,
        "move-source", true,
        "spawn-clone", true,
        "place-tower", true,
        "select-location", true
    )
    if !supportedKinds.Has(kind)
        throw Error("Unsupported spatial action kind: " kind)

    return {
        kind: kind,
        label: label,
        sourceId: sourceId,
        targetId: targetId,
        phase: "NEW",
        terminal: false,
        failureReason: "",
        evidence: [],
        attempts: [],
        positiveVerified: false,
        coordinatesCommitted: false
    }
}

SpatialActionTransition(action, nextPhase, evidence := "") {
    if action.terminal
        throw Error(action.label " is already terminal in phase " action.phase ".")

    allowed := Map(
        "NEW", "PREPARE",
        "PREPARE", "ACTIVATE",
        "ACTIVATE", "CONFIRM_MODE",
        "CONFIRM_MODE", "SELECT_TARGET",
        "SELECT_TARGET", "CONFIRM_TARGET",
        "CONFIRM_TARGET", "ENTER_DESTINATION_MODE",
        "ENTER_DESTINATION_MODE", "SELECT_DESTINATION",
        "SELECT_DESTINATION", "WAIT_SETTLE",
        "WAIT_SETTLE", "POSITIVE_VERIFY",
        "POSITIVE_VERIFY", "SUCCESS"
    )
    if !allowed.Has(action.phase) || allowed[action.phase] != nextPhase
        throw Error(action.label " invalid spatial phase transition " action.phase " -> " nextPhase ".")

    action.phase := nextPhase
    action.evidence.Push({ phase: nextPhase, detail: evidence })
    if (nextPhase = "SUCCESS") {
        action.terminal := true
        action.positiveVerified := true
    }
    return true
}

SpatialActionPrepare(action, evidence := "validated") {
    return SpatialActionTransition(action, "PREPARE", evidence)
}

SpatialActionActivate(action, evidence := "input_sent") {
    return SpatialActionTransition(action, "ACTIVATE", evidence)
}

SpatialActionConfirmAbilityMode(action, modeObserved, ordinaryPanelOpened := false, evidence := "") {
    if ordinaryPanelOpened {
        SpatialActionFail(action, "ability_mode_not_entered")
        return false
    }
    if !modeObserved {
        SpatialActionFail(action, "ability_mode_not_entered")
        return false
    }
    return SpatialActionTransition(action, "CONFIRM_MODE", evidence)
}

SpatialActionSelectTarget(action, evidence := "target_input_sent") {
    return SpatialActionTransition(action, "SELECT_TARGET", evidence)
}

SpatialActionConfirmTarget(action, targetAccepted, ordinaryPanelOpened := false, rejected := false, evidence := "") {
    if ordinaryPanelOpened {
        SpatialActionFail(action, "ability_mode_not_entered")
        return false
    }
    if rejected {
        SpatialActionFail(action, "target_rejected")
        return false
    }
    if !targetAccepted {
        SpatialActionFail(action, "target_not_accepted")
        return false
    }
    return SpatialActionTransition(action, "CONFIRM_TARGET", evidence)
}

SpatialActionEnterDestinationMode(action, evidence := "destination_mode_observed") {
    return SpatialActionTransition(action, "ENTER_DESTINATION_MODE", evidence)
}

SpatialActionBeginAttempt(action, x, y) {
    if action.terminal
        throw Error(action.label " cannot start an attempt after " action.phase ".")
    if (action.phase != "ENTER_DESTINATION_MODE")
        throw Error(action.label " cannot start a destination attempt in phase " action.phase ".")

    attempt := {
        index: action.attempts.Length + 1,
        x: x,
        y: y,
        inputSent: false,
        rejected: false,
        rejectionReason: "",
        confirmed: false,
        failureReason: "",
        evidence: 0
    }
    action.attempts.Push(attempt)
    return attempt
}

SpatialActionSelectDestination(action, attempt, evidence := "destination_input_sent") {
    if attempt.rejected
        return false
    attempt.inputSent := true
    return SpatialActionTransition(action, "SELECT_DESTINATION", evidence)
}

SpatialActionWaitForSettle(action, evidence := "waiting_for_observable_result") {
    return SpatialActionTransition(action, "WAIT_SETTLE", evidence)
}

SpatialActionRejectAttempt(action, attempt, reason) {
    ; Rejection is deliberately sticky. Nothing clears these fields, even if
    ; Roblox later removes its transient red error message.
    attempt.rejected := true
    if (attempt.rejectionReason = "")
        attempt.rejectionReason := (reason != "" ? reason : "explicit_rejection")
    attempt.confirmed := false
    attempt.failureReason := attempt.rejectionReason
    if !action.terminal
        action.phase := "ENTER_DESTINATION_MODE"
    return false
}

SpatialActionEvidenceFlag(evidence, property, fallback := false) {
    if IsObject(evidence) && evidence.HasOwnProp(property)
        return !!evidence.%property%
    return fallback
}

SpatialActionVerifyAttempt(action, attempt, evidence) {
    if attempt.rejected
        return false
    if (action.phase != "WAIT_SETTLE")
        throw Error(action.label " cannot verify a destination in phase " action.phase ".")

    attempt.evidence := evidence
    if SpatialActionEvidenceFlag(evidence, "explicitRejection")
        return SpatialActionRejectAttempt(action, attempt,
            evidence.HasOwnProp("rejectionReason") ? evidence.rejectionReason : "explicit_rejection")

    destinationAccepted := SpatialActionEvidenceFlag(evidence, "destinationAccepted")
    destinationChanged := SpatialActionEvidenceFlag(evidence, "destinationRegionChanged")
    destinationPanel := SpatialActionEvidenceFlag(evidence, "destinationPanelConfirmed")

    if (action.kind = "move-target" || action.kind = "move-source") {
        confirmed := destinationAccepted
            && SpatialActionEvidenceFlag(evidence, "originRegionChanged")
            && destinationChanged
            && destinationPanel
            && !SpatialActionEvidenceFlag(evidence, "originPanelConfirmed")
    } else if (action.kind = "spawn-clone") {
        confirmed := destinationAccepted
            && destinationChanged
            && destinationPanel
            && SpatialActionEvidenceFlag(evidence, "sourcePanelConfirmed")
    } else if (action.kind = "select-location") {
        confirmed := destinationAccepted
            && destinationChanged
            && SpatialActionEvidenceFlag(evidence, "abilityStateChanged")
    } else {
        confirmed := destinationAccepted && destinationChanged && destinationPanel
    }

    if !confirmed {
        attempt.failureReason := "destination_not_confirmed"
        action.phase := "ENTER_DESTINATION_MODE"
        return false
    }

    attempt.confirmed := true
    SpatialActionTransition(action, "POSITIVE_VERIFY", "positive_contract_satisfied")
    SpatialActionTransition(action, "SUCCESS", "positive_observable_success")
    return true
}

SpatialActionFail(action, reason) {
    if action.terminal
        return false
    action.failureReason := (reason != "" ? reason : "spatial_action_failed")
    action.phase := "FAILED"
    action.terminal := true
    action.positiveVerified := false
    action.evidence.Push({ phase: "FAILED", detail: action.failureReason })
    return false
}

SpatialActionCanCommitCoordinates(action) {
    if (action.phase != "SUCCESS" || !action.terminal || !action.positiveVerified)
        return false
    if (action.attempts.Length = 0)
        return false
    attempt := action.attempts[action.attempts.Length]
    return attempt.confirmed && !attempt.rejected
}

SpatialActionMarkCoordinatesCommitted(action) {
    if !SpatialActionCanCommitCoordinates(action)
        throw Error(action.label " refused coordinate mutation without positive verification.")
    action.coordinatesCommitted := true
    return true
}
