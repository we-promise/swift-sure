/// Hears how each server check and sign-in ended, to keep the details a
/// person can share and to report fixed categories where they are allowed.
@MainActor
protocol ConnectionEventRecording: AnyObject {
  func record(_ report: ServerCheckReport)
  func record(_ report: SignInReport)
}
