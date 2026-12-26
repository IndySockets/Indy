unit IdTestFTPCommon;

interface

uses
  IdTest;

type

  TIdTestFTPCommon = class(TIdTest)
  published
    procedure TestAddMissingYear;
  end;

implementation

uses
  SysUtils,
  IdFTPCommon;

// Servers omit the year for files from the last 6 months. A file can also be
// dated 1 day ahead if the server is in a different timezone.
// Note: the 1 day ahead check only covers a change of year on December 31.
procedure TIdTestFTPCommon.TestAddMissingYear;
var
  LToday, I: Integer;
  LYear, LMonth, LDay: Word;
  LResult: Cardinal;
begin
  LToday := Trunc(Now);
  for I := LToday - 180 to LToday + 1 do begin
    DecodeDate(I, LYear, LMonth, LDay);
    LResult := AddMissingYear(LDay, LMonth);
    Assert(LResult = LYear);
  end;
end;

initialization

  TIdTest.RegisterTest(TIdTestFTPCommon);

end.
