unit IdTestDateTimeStamp;

interface

uses
  IdTest,
  IdDateTimeStamp,
  SysUtils;

type

  TIdTestDateTimeStamp = class(TIdTest)
  published
    procedure TestSet;
    procedure TestSetTime;
    procedure TestSetEveryDay;
  end;

implementation

procedure TIdTestDateTimeStamp.TestSet;
var
 D: TIdDateTimeStamp;
const
 cYear=2005;
 cMonth=12;
 cDay=31;
begin
 D := TIdDateTimeStamp.Create(nil);
 try
 D.SetFromTDateTime(EncodeDate(cYear, cMonth, cDay));
 Assert(d.Year=cYear);
 Assert(d.MonthOfYear=cMonth);
 Assert(D.DayOfMonth=cDay);
 finally
   FreeAndNil(d);
 end;
end;

procedure TIdTestDateTimeStamp.TestSetTime;
var
  D: TIdDateTimeStamp;
begin
  D := TIdDateTimeStamp.Create(nil);
  try
    D.SetFromTDateTime(EncodeDate(2026, 3, 10) + EncodeTime(23, 59, 58, 0));
    Assert(D.Year = 2026);
    Assert(D.MonthOfYear = 3);
    Assert(D.DayOfMonth = 10);
    Assert(D.HourOf24Day = 23);
    Assert(D.MinuteOfHour = 59);
    Assert(D.SecondOfMinute = 58);
  finally
    FreeAndNil(D);
  end;
end;

// covers leap years (2000, 2004) and non-leap years (1900, 2001)
procedure TIdTestDateTimeStamp.TestSetEveryDay;
const
  cYears: array[0..3] of Word = (1900, 2000, 2001, 2004);
var
  D: TIdDateTimeStamp;
  I, LDate: Integer;
  LYear, LMonth, LDay: Word;
begin
  D := TIdDateTimeStamp.Create(nil);
  try
    for I := Low(cYears) to High(cYears) do begin
      for LDate := Trunc(EncodeDate(cYears[I], 1, 1)) to Trunc(EncodeDate(cYears[I], 12, 31)) do begin
        DecodeDate(LDate, LYear, LMonth, LDay);
        D.SetFromTDateTime(LDate);
        Assert(D.Year = LYear);
        Assert(D.MonthOfYear = LMonth);
        Assert(D.DayOfMonth = LDay);
      end;
    end;
  finally
    FreeAndNil(D);
  end;
end;

initialization

  TIdTest.RegisterTest(TIdTestDateTimeStamp);

end.
