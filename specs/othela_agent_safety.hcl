# Formal specification of the Othela Agent local safety lifecycle (HIP-0001).
# Checked with Naughtian Edda (edda check specs/othela_agent_safety.hcl).
#
# Encodes boolean flags as 0 or 1 for Edda language version 0:
# - disk_halt / unhalted: sticky halt file (<workspace>/halt.json)
# - commit_signed / commit_unsigned: SSH commit signature verification status
# - check_passed / check_pending: ansible-playbook --check --diff gate
# - applying / not_applying: mutating apply execution in progress
# - crash_unrecorded / crash_clear: kill -9 occurred during apply and awaits recovery

state {
  server_up        = 1
  disk_halt        = 0
  unhalted         = 1
  commit_signed    = 0
  commit_unsigned  = 1
  check_passed     = 0
  check_pending    = 1
  applying         = 0
  not_applying     = 1
  crash_unrecorded = 0
  crash_clear      = 1
  commit_completed = 0
  interrupted_log  = []
}

step "PushSignedCommit" {
  when  = not_applying >= 1
  after = {
    commit_signed    = 1
    commit_unsigned  = 0
    check_passed     = 0
    check_pending    = 1
    commit_completed = 0
  }
}

step "RogueServerOrPushUnsignedCommit" {
  when  = not_applying >= 1
  after = {
    commit_signed    = 0
    commit_unsigned  = 1
    check_passed     = 0
    check_pending    = 1
    commit_completed = 0
  }
}

step "ServerGoesOffline" {
  when  = server_up >= 1
  after = { server_up = 0 }
}

step "ServerComesOnline" {
  when  = server_up <= 0
  after = { server_up = 1 }
}

step "WriteStickyHalt" {
  when  = (unhalted + not_applying) >= 2
  after = {
    disk_halt = 1
    unhalted  = 0
  }
}

step "ResumeFromHalt" {
  when  = (disk_halt + not_applying) >= 2
  after = {
    disk_halt = 0
    unhalted  = 1
  }
}

step "RecoverInterruptedApply" {
  when  = (crash_unrecorded + not_applying) >= 2
  after = {
    interrupted_log  = append(interrupted_log, "interrupted")
    crash_unrecorded = 0
    crash_clear      = 1
    check_passed     = 0
    check_pending    = 1
  }
}

step "RunCheckPass" {
  when  = (unhalted + crash_clear + commit_signed + check_pending + not_applying) >= 5
  after = {
    check_passed  = 1
    check_pending = 0
  }
}

step "RunCheckFail" {
  when  = (unhalted + crash_clear + check_pending + not_applying) >= 4
  after = {
    check_passed  = 0
    check_pending = 1
  }
}

step "StartAutoApply" {
  when  = (unhalted + crash_clear + commit_signed + check_passed + not_applying) >= 5
  after = {
    applying     = 1
    not_applying = 0
  }
}

step "FinishAutoApply" {
  when  = applying >= 1
  after = {
    applying         = 0
    not_applying     = 1
    commit_completed = 1
  }
}

step "Kill9DuringApply" {
  when  = applying >= 1
  after = {
    applying         = 0
    not_applying     = 1
    crash_unrecorded = 1
    crash_clear      = 0
    commit_completed = 0
    check_passed     = 0
    check_pending    = 1
  }
}

invariant "a halted agent does not apply playbooks" {
  check = (disk_halt + applying) <= 1
}

invariant "auto apply does not run before check passes" {
  check = (applying + check_pending) <= 1
}

invariant "auto apply does not run an unsigned commit" {
  check = (applying + commit_unsigned) <= 1
}

invariant "an interrupted apply is recorded before a commit completes" {
  check = (crash_unrecorded + commit_completed) <= 1
}

constraint {
  check = length(interrupted_log) <= 2
}
