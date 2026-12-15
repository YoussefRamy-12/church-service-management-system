sealed class PointsSeasonResetException implements Exception {
  const PointsSeasonResetException();
}

class PointsSeasonResetWrongPasswordException extends PointsSeasonResetException {
  const PointsSeasonResetWrongPasswordException();
}

class PointsSeasonResetTooManyAttemptsException extends PointsSeasonResetException {
  const PointsSeasonResetTooManyAttemptsException();
}

class PointsSeasonResetUnauthorizedException extends PointsSeasonResetException {
  const PointsSeasonResetUnauthorizedException();
}

class PointsSeasonResetNameMismatchException extends PointsSeasonResetException {
  const PointsSeasonResetNameMismatchException();
}

class PointsSeasonResetNotSignedInException extends PointsSeasonResetException {
  const PointsSeasonResetNotSignedInException();
}

class PointsSeasonResetNoOpenSeasonException extends PointsSeasonResetException {
  const PointsSeasonResetNoOpenSeasonException();
}

class PointsSeasonResetOfflineException extends PointsSeasonResetException {
  const PointsSeasonResetOfflineException();
}

class PointsSeasonResetUnexpectedException extends PointsSeasonResetException {
  const PointsSeasonResetUnexpectedException();
}
