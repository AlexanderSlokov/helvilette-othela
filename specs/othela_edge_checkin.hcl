# Formal specification of the multi-node Othela Agent <-> Control Plane checkin protocol (HIP-0001).
# Checked with Naughtian Edda: edda check specs/othela_edge_checkin.hcl
#
# Models 1 Control Plane, 3 Edge Agents, and 1 Git repository:
# - Ungated groups (!canary_gated) fail open on server outage (MiG-21 autonomy).
# - Canary-gated groups (canary_gated, max_concurrent = 1) grant at most one rollout lease
#   (slot_holder) at a time and hold new commits when the server is unreachable.
# - Safe lease reclamation requires agentApplyTimeout < serverSlotLeaseTTL, so a crashed node
#   is idle before the server reclaims its silent slot.
# - Sticky disk halt survives control plane crashes on every node.
# - Two-layer trust blocks auto-apply on unsigned commits even when assigned by the server.

const {
  nodes = set("node1", "node2", "node3")
}

state {
  server_up     = true
  server_halt   = false
  canary_gated  = true
  slot_holder   = "none"
  commit_signed = true
  disk_halt     = { for n in nodes : n => false }
  phase         = { for n in nodes : n => "idle" }
  events        = 0
}

step "ServerCrash" {
  when  = server_up
  after = {
    server_up = false
    events    = events + 1
  }
}

step "ServerRecover" {
  when  = !server_up
  after = {
    server_up = true
    events    = events + 1
  }
}

step "SwitchGroupToUngated" {
  when  = server_up && canary_gated && all([for n in nodes : phase[n] == "idle"])
  after = {
    canary_gated = false
    slot_holder  = "none"
  }
}

step "SwitchGroupToCanary" {
  when  = server_up && !canary_gated && all([for n in nodes : phase[n] == "idle"])
  after = {
    canary_gated = true
    slot_holder  = "none"
  }
}

step "PushUnsignedCommit" {
  when  = all([for n in nodes : phase[n] == "idle"])
  after = { commit_signed = false }
}

step "PushSignedCommit" {
  when  = all([for n in nodes : phase[n] == "idle"])
  after = { commit_signed = true }
}

step "OperatorHaltFleet" {
  when  = server_up && !server_halt
  after = { server_halt = true }
}

step "OperatorResumeFleet" {
  when  = server_up && server_halt
  after = { server_halt = false }
}

step "NodeCheckinReceivesHalt" {
  for_each = nodes
  when     = server_up && server_halt && phase[each] == "idle" && !disk_halt[each]
  after    = { disk_halt[each] = true }
}

step "NodeExplicitResume" {
  for_each = nodes
  when     = server_up && !server_halt && disk_halt[each] && phase[each] == "idle"
  after    = { disk_halt[each] = false }
}

step "NodeCheckinCanaryProceed" {
  for_each = nodes
  when     = server_up && !server_halt && canary_gated && slot_holder == "none" && !disk_halt[each] && phase[each] == "idle" && commit_signed
  after = {
    slot_holder = each
    phase[each] = "applying"
  }
}

step "NodeCrashDuringCanaryApply" {
  for_each = nodes
  when     = canary_gated && phase[each] == "applying" && slot_holder == each
  after    = { phase[each] = "idle" }
}

step "ServerReclaimExpiredSlot" {
  for_each = nodes
  when     = server_up && slot_holder == each && phase[each] == "idle"
  after    = { slot_holder = "none" }
}

step "NodeFinishCanaryApply" {
  for_each = nodes
  when     = canary_gated && phase[each] == "applying" && slot_holder == each
  after = {
    phase[each] = "idle"
    slot_holder = "none"
  }
}

step "NodeApplyUngatedOrFailOpen" {
  for_each = nodes
  when     = !canary_gated && !disk_halt[each] && phase[each] == "idle" && commit_signed
  after    = { phase[each] = "applying" }
}

step "NodeFinishUngatedApply" {
  for_each = nodes
  when     = !canary_gated && phase[each] == "applying"
  after    = { phase[each] = "idle" }
}

invariant "1 node applies a new commit at a time when canary gate is active" {
  check = !canary_gated || all([for n in nodes : all([for m in nodes : phase[n] != "applying" || phase[m] != "applying" || n == m])])
}

invariant "no node applies while halted on disk" {
  check = all([for n in nodes : !disk_halt[n] || phase[n] != "applying"])
}

invariant "no node auto applies an unsigned commit" {
  check = all([for n in nodes : phase[n] != "applying" || commit_signed])
}

constraint {
  check = events <= 2
}
