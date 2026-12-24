// ─────────────────────────────────────────────────────────────────────────────
//  SMART GUIDE — L1 help text for the MIS screens.
//
//  All words the guide shows live in this one file so anyone can change them
//  without touching screen code. Keep sentences short and plain.
//
//  Bump [tourVersion] when a tour changes a lot: everybody sees it once more.
// ─────────────────────────────────────────────────────────────────────────────

class GuideStep {
  final String title;
  final String body;
  const GuideStep(this.title, this.body);
}

class GuideTopic {
  /// One line: what the screen is for.
  final String purpose;

  /// Short first-visit tour (shown once as a card at the top of the screen).
  final List<GuideStep> tour;

  /// Longer help in the "?" sheet: heading → text.
  final List<GuideStep> help;

  const GuideTopic({required this.purpose, required this.tour, required this.help});
}

class GuideContent {
  GuideContent._();

  static const int tourVersion = 1;

  static const tasks = GuideTopic(
    purpose: 'Your own to-do list. Work time is measured from Start to Done.',
    tour: [
      GuideStep('Press Start when you begin',
          'The clock runs only while a task is In Progress. Pause puts it On Hold and stops the clock.'),
      GuideStep('Swipe to act fast',
          'Swipe right to Start, or to mark Done. Swipe left to Pause or Resume. Long-press a task for more.'),
      GuideStep('Done locks the task',
          'You get 5 seconds to Undo. After that, only a higher level can reopen it.'),
    ],
    help: [
      GuideStep('Statuses',
          'To Do: not started.\nIn Progress: clock is running.\nOn Hold: paused, clock stopped.\nDone: finished and locked.\nCancelled: dropped.'),
      GuideStep('Groups',
          'Open tasks are grouped as Overdue, Due today, This week, Later and No date, so the urgent ones are on top.'),
      GuideStep('Swipe and long-press',
          'Swipe right: Start (To Do) or Done (In Progress / On Hold).\nSwipe left: Pause or Resume.\nLong-press: change due date or priority, or add a comment.'),
      GuideStep('How it counts in your score',
          'On time: finished before the due date and time.\nTime vs estimate: worked time compared with your estimate.\nQuality: every reopen counts as rework.\nTasks with no due date do not count for on-time.'),
      GuideStep('Reopening',
          'A Done task is locked. Open it and tap Request reopen with a reason. Your manager, or whoever gave you the task, decides.'),
    ],
  );

  static const followups = GuideTopic(
    purpose: 'Agendas passed from person to person. Only one person holds an agenda at a time.',
    tour: [
      GuideStep('"With me" is your turn',
          'These agendas are waiting on you. Others cannot move until you finish your step.'),
      GuideStep('Start, then hand off or return',
          'Press Start when you pick it up. When your part is done, hand it to the next person or return it to the supervisor.'),
      GuideStep('Supervisors review',
          '"To review" lists agendas returned to you. Accept & close, or send it back for rework.'),
    ],
    help: [
      GuideStep('Tabs',
          'With me: your active steps.\nTo review: agendas you supervise that came back.\nAll mine: everything you are part of.'),
      GuideStep('Relay chain',
          'Each step shows who had it, the instruction, their note and whether it was on time.'),
      GuideStep('How it counts in your score',
          'Pick-up speed: how quickly you press Start after it is handed to you.\nOn time: finishing your step before its target date.\nQuality: a step sent back counts as rework.'),
      GuideStep('Notifications',
          'The next person gets a WhatsApp message on every hand-off, return and send-back.'),
    ],
  );

  static const performance = GuideTopic(
    purpose: 'Your score out of 100, worked out from your own work. Only you, HR and super admin can see it.',
    tour: [
      GuideStep('Each part has a weight',
          'The bars show how you did on each part. Parts with no data are left out and the rest are re-weighted.'),
      GuideStep('Look at "Biggest gain"',
          'It names the weakest part and how to improve it. Fixing that part moves your score the most.'),
    ],
    help: [
      GuideStep('Grades', '85 and above: Excellent.\n70–84: Good.\n50–69: Average.\nBelow 50: Needs Improvement.'),
      GuideStep('What is never counted against you',
          'Work that is not due yet is never late. A period with little data is marked, so read it with care.'),
      GuideStep('Week or month',
          'Switch between this week and this month. The trend shows earlier periods. Tap a point to read it.'),
    ],
  );

  // ── inline hints (shown at the moment they matter) ──
  static const hintNoDueDate = 'No due date: this task will not count for your on-time score.';
  static const hintNoEstimate = 'Add an estimate to earn the "Time vs estimate" points.';
  static const hintStartFirst = 'Press Start when work begins, so your time is measured. Done needs a Start first.';
  static const hintCannotStart = 'Only the person this task is assigned to can start it.';
  static const hintCannotEdit = 'Only the person this task is assigned to (or whoever gave it) can change it.';
  static const hintLocked = 'Done and locked. Only a higher level can reopen it.';

  static const emptyOpenTasks = 'Nothing open. Tap New task to add one, for example "Call supplier at 3pm".';
  static const emptyDoneTasks = 'No finished tasks yet. Tasks you mark Done show up here.';
  static const offline = 'You are offline. Pull down to try again once you are back online.';
}
