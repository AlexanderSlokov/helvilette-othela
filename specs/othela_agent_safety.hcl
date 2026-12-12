# Formal specification of the Othela Agent local safety lifecycle (HIP-0001).
# Checked with Naughtian Edda: edda check specs/othela_agent_safety.hcl

state {
  server_up        = true
  disk_halt        = false
  commit_signed    = false
  check_passed     = false
  phase            = "idle"
  crash_unrecorded = false
  commit_completed = false
  interrupted_log  = []
}

step "PushSignedCommit" {
  when  = phase == "idle"
  after = {
    commit_signed    = true
    check_passed     = false
    commit_completed = false
  }
}

step "RogueServerOrPushUnsignedCommit" {
  when  = phase == "idle"
  after = {
    commit_signed    = false
    check_passed     = false
    commit_completed = false
  }
}

step "ServerGoesOffline" {
  when  = server_up
  after = { server_up = false }
}

step "ServerComesOnline" {
  when  = !server_up
  after = { server_up = true }
}

step "WriteStickyHalt" {
  when  = !disk_halt && phase == "idle"
  after = { disk_halt = true }
}

step "ResumeFromHalt" {
  when  = disk_halt && phase == "idle"
  after = { disk_halt = false }
}

step "RecoverInterruptedApply" {
  when  = crash_unrecorded && phase == "idle"
  after = {
    interrupted_log  = append(interrupted_log, "interrupted")
    crash_unrecorded = false
    check_passed     = false
  }
}

step "RunCheckPass" {
  when  = !disk_halt && !crash_unrecorded && commit_signed && !check_passed && phase == "idle"
  after = { check_passed = true }
}

step "RunCheckFail" {
  when  = !disk_halt && !crash_unrecorded && !check_passed && phase == "idle"
  after = { check_passed = false }
}

step "StartAutoApply" {
  when  = !disk_halt && !crash_unrecorded && commit_signed && check_passed && phase == "idle"
  after = { phase = "applying" }
}

step "FinishAutoApply" {
  when  = phase == "applying"
  after = {
    phase            = "idle"
    commit_completed = true
  }
}

step "Kill9DuringApply" {
  when  = phase == "applying"
  after = {
    phase            = "idle"
    crash_unrecorded = true
    commit_completed = false
    check_passed     = false
  }
}

invariant "a halted agent does not apply playbooks" {
  check = !disk_halt || phase != "applying"
}

invariant "auto apply does not run before check passes" {
  check = phase != "applying" || check_passed
}

invariant "auto apply does not run an unsigned commit" {
  check = phase != "applying" || commit_signed
}

invariant "an interrupted apply is recorded before a commit completes" {
  check = !crash_unrecorded || !commit_completed
}

constraint {
  check = length(interrupted_log) <= 2
}
