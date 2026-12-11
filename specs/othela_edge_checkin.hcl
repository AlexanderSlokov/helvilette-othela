# Formal specification of the Othela Agent <-> Control Plane checkin protocol (HIP-0001).
# Checked with Naughtian Edda (edda check specs/othela_edge_checkin.hcl).
#
# Models 1 Control Plane, 2 Edge Agents (node1, node2), and 1 Git repository:
# - Ungated groups (canary_gated = 0, ungated = 1) fail open on server outage (MiG-21 autonomy).
# - Canary-gated groups (canary_gated = 1, ungated = 0, max_concurrent = 1) hold new commits
#   until the control plane grants the single rollout slot (slot_free = 1), preventing a
#   network partition or server crash from breaking the canary gate.
# - Sticky disk halt survives control plane crashes on every node.
# - Two-layer trust prevents auto-apply on unsigned commits even when assigned by the server.

state {
  server_up          = 1
  server_down        = 0
  server_halt        = 0
  server_no_halt     = 1
  canary_gated       = 1
  ungated            = 0
  slot_free          = 1
  commit_signed      = 1
  commit_unsigned    = 0
  node1_disk_halt    = 0
  node1_unhalted     = 1
  node1_idle         = 1
  node1_applying_new = 0
  node1_holds_slot   = 0
  node2_disk_halt    = 0
  node2_unhalted     = 1
  node2_idle         = 1
  node2_applying_new = 0
  node2_holds_slot   = 0
  events             = 0
}

step "ServerCrash" {
  when  = server_up >= 1
  after = {
    server_up   = 0
    server_down = 1
    events      = events + 1
  }
}

step "ServerRecover" {
  when  = server_down >= 1
  after = {
    server_up   = 1
    server_down = 0
    events      = events + 1
  }
}

step "SwitchGroupToUngated" {
  when  = (server_up + canary_gated + node1_idle + node2_idle) >= 4
  after = {
    canary_gated     = 0
    ungated          = 1
    slot_free        = 1
    node1_holds_slot = 0
    node2_holds_slot = 0
  }
}

step "SwitchGroupToCanary" {
  when  = (server_up + ungated + node1_idle + node2_idle) >= 4
  after = {
    canary_gated = 1
    ungated      = 0
    slot_free    = 1
  }
}

step "PushUnsignedCommit" {
  when  = (node1_idle + node2_idle) >= 2
  after = {
    commit_signed   = 0
    commit_unsigned = 1
  }
}

step "PushSignedCommit" {
  when  = (node1_idle + node2_idle) >= 2
  after = {
    commit_signed   = 1
    commit_unsigned = 0
  }
}

step "OperatorHaltFleet" {
  when  = (server_up + server_no_halt) >= 2
  after = {
    server_halt    = 1
    server_no_halt = 0
  }
}

step "OperatorResumeFleet" {
  when  = (server_up + server_halt) >= 2
  after = {
    server_halt    = 0
    server_no_halt = 1
  }
}

step "Node1CheckinReceivesHalt" {
  when  = (server_up + server_halt + node1_idle + node1_unhalted) >= 4
  after = {
    node1_disk_halt = 1
    node1_unhalted  = 0
  }
}

step "Node2CheckinReceivesHalt" {
  when  = (server_up + server_halt + node2_idle + node2_unhalted) >= 4
  after = {
    node2_disk_halt = 1
    node2_unhalted  = 0
  }
}

step "Node1ExplicitResume" {
  when  = (server_up + server_no_halt + node1_disk_halt + node1_idle) >= 4
  after = {
    node1_disk_halt = 0
    node1_unhalted  = 1
  }
}

step "Node2ExplicitResume" {
  when  = (server_up + server_no_halt + node2_disk_halt + node2_idle) >= 4
  after = {
    node2_disk_halt = 0
    node2_unhalted  = 1
  }
}

step "Node1CheckinCanaryProceed" {
  when  = (server_up + server_no_halt + canary_gated + slot_free + node1_unhalted + node1_idle + commit_signed) >= 7
  after = {
    slot_free          = 0
    node1_holds_slot   = 1
    node1_idle         = 0
    node1_applying_new = 1
  }
}

step "Node2CheckinCanaryProceed" {
  when  = (server_up + server_no_halt + canary_gated + slot_free + node2_unhalted + node2_idle + commit_signed) >= 7
  after = {
    slot_free          = 0
    node2_holds_slot   = 1
    node2_idle         = 0
    node2_applying_new = 1
  }
}

step "Node1CrashDuringCanaryApply" {
  when  = (node1_applying_new + node1_holds_slot) >= 2
  after = {
    node1_applying_new = 0
    node1_idle         = 1
  }
}

# Safe lease reclamation requires agentApplyTimeout < serverSlotLeaseTTL,
# so node1 has stopped applying before the server reclaims its silent slot.
step "ServerReclaimExpiredNode1Slot" {
  when  = (server_up + node1_holds_slot + node1_idle) >= 3
  after = {
    node1_holds_slot = 0
    slot_free        = 1
  }
}

step "Node1FinishCanaryApply" {
  when  = (node1_applying_new + node1_holds_slot) >= 2
  after = {
    node1_applying_new = 0
    node1_idle         = 1
    node1_holds_slot   = 0
    slot_free          = 1
  }
}

step "Node2CrashDuringCanaryApply" {
  when  = (node2_applying_new + node2_holds_slot) >= 2
  after = {
    node2_applying_new = 0
    node2_idle         = 1
  }
}

step "ServerReclaimExpiredNode2Slot" {
  when  = (server_up + node2_holds_slot + node2_idle) >= 3
  after = {
    node2_holds_slot = 0
    slot_free        = 1
  }
}

step "Node2FinishCanaryApply" {
  when  = (node2_applying_new + node2_holds_slot) >= 2
  after = {
    node2_applying_new = 0
    node2_idle         = 1
    node2_holds_slot   = 0
    slot_free          = 1
  }
}

step "Node1ApplyUngatedOrFailOpen" {
  when  = (ungated + node1_unhalted + node1_idle + commit_signed) >= 4
  after = {
    node1_idle         = 0
    node1_applying_new = 1
  }
}

step "Node2ApplyUngatedOrFailOpen" {
  when  = (ungated + node2_unhalted + node2_idle + commit_signed) >= 4
  after = {
    node2_idle         = 0
    node2_applying_new = 1
  }
}

step "Node1FinishUngatedApply" {
  when  = (node1_applying_new + ungated) >= 2
  after = {
    node1_applying_new = 0
    node1_idle         = 1
  }
}

step "Node2FinishUngatedApply" {
  when  = (node2_applying_new + ungated) >= 2
  after = {
    node2_applying_new = 0
    node2_idle         = 1
  }
}

invariant "at most one node applies a new commit when canary gate is active" {
  check = (canary_gated + node1_applying_new + node2_applying_new) <= 2
}

invariant "node 1 does not apply while halted on disk" {
  check = (node1_disk_halt + node1_applying_new) <= 1
}

invariant "node 2 does not apply while halted on disk" {
  check = (node2_disk_halt + node2_applying_new) <= 1
}

invariant "node 1 does not auto apply an unsigned commit" {
  check = (node1_applying_new + commit_unsigned) <= 1
}

invariant "node 2 does not auto apply an unsigned commit" {
  check = (node2_applying_new + commit_unsigned) <= 1
}

constraint {
  check = events <= 3
}
