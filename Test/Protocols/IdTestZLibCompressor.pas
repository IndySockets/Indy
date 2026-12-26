unit IdTestZLibCompressor;

interface

uses
  IdTest;

type

  TIdTestZLibCompressor = class(TIdTest)
  private
    procedure CheckTruncated(const AFlag: Byte);
  published
    procedure TestGZip;
    procedure TestGZipWithNameAndComment;
    procedure TestGZipTruncatedName;
    procedure TestGZipTruncatedComment;
  end;

implementation

uses
  Classes,
  SysUtils,
  IdGlobal,
  IdCompressorZLib;

const
  // 'hello indy', deflated, followed by the CRC32 and the size
  cData: array[0..19] of Byte = (
    $CB, $48, $CD, $C9, $C9, $57, $C8, $CC, $4B, $A9, $04, $00,
    $6F, $D0, $50, $E8, $0A, $00, $00, $00);

function Decompress(const AFlags: Byte; const AExtraHeader: array of Byte;
  const AIncludeData: Boolean): string;
const
  cHeader: array[0..9] of Byte = ($1F, $8B, 8, 0, 0, 0, 0, 0, 0, 3);
var
  LIn, LOut: TMemoryStream;
  LCompressor: TIdCompressorZLib;
begin
  LIn := TMemoryStream.Create;
  try
    LOut := TMemoryStream.Create;
    try
      LIn.WriteBuffer(cHeader, SizeOf(cHeader));
      LIn.Position := 3;
      LIn.WriteBuffer(AFlags, 1);
      LIn.Position := SizeOf(cHeader);
      if Length(AExtraHeader) > 0 then begin
        LIn.WriteBuffer(AExtraHeader[0], Length(AExtraHeader));
      end;
      if AIncludeData then begin
        LIn.WriteBuffer(cData, SizeOf(cData));
      end;
      LIn.Position := 0;
      LCompressor := TIdCompressorZLib.Create(nil);
      try
        LCompressor.DecompressGZipStream(LIn, LOut);
      finally
        LCompressor.Free;
      end;
      LOut.Position := 0;
      Result := ReadStringFromStream(LOut);
    finally
      LOut.Free;
    end;
  finally
    LIn.Free;
  end;
end;

procedure TIdTestZLibCompressor.CheckTruncated(const AFlag: Byte);
var
  LRaised: Boolean;
begin
  LRaised := False;
  try
    Decompress(AFlag, [Ord('a'), Ord('b'), Ord('c')], False);
  except
    on E: EIdEndOfStream do begin
      LRaised := True;
    end;
  end;
  Assert(LRaised);
end;

procedure TIdTestZLibCompressor.TestGZip;
var
  LText: string;
begin
  LText := Decompress(0, [], True);
  Assert(LText = 'hello indy');
end;

procedure TIdTestZLibCompressor.TestGZipWithNameAndComment;
var
  LText: string;
begin
  LText := Decompress($18, [Ord('a'), 0, Ord('b'), 0], True);
  Assert(LText = 'hello indy');
end;

procedure TIdTestZLibCompressor.TestGZipTruncatedName;
begin
  CheckTruncated($8);
end;

procedure TIdTestZLibCompressor.TestGZipTruncatedComment;
begin
  CheckTruncated($10);
end;

initialization

  TIdTest.RegisterTest(TIdTestZLibCompressor);

end.
