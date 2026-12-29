import os

/// Spotter's own lines in the Mac's log, never sent anywhere: a source starting to fail and recovering, a file that
/// won't load, approvals asked for and given, alerts that fire. Read them with
/// `log stream --predicate 'subsystem == "dev.spotter.Spotter"'` (or Console.app). Values from your files are shown,
/// never secrets: those only ever go into request headers.
public let log = Logger(subsystem: "dev.spotter.Spotter", category: "spotter")
