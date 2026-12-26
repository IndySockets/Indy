unit IdTestMessageParts;

interface

uses
  IdTest;

type

  TIdTestMessageParts = class(TIdTest)
  published
    procedure TestNested;
    procedure TestNestedThenTopLevel;
    procedure TestPartBeforeParent;
    procedure TestParentMissing;
    procedure TestParentNotMultipart;
    procedure TestParentAlreadyClosed;
    procedure TestSaveAfterFixingParent;
  end;

implementation

uses
  Classes,
  SysUtils,
  IdMessage,
  IdMessageParts,
  IdText;

type
  // fails instead of using up all of the memory if there is an endless loop
  TLimitedStream = class(TMemoryStream)
  public
    function Write(const Buffer; Count: Longint): Longint; override;
  end;

function TLimitedStream.Write(const Buffer; Count: Longint): Longint;
begin
  if Size > 100000 then begin
    raise Exception.Create('Endless loop');
  end;
  Result := inherited Write(Buffer, Count);
end;

procedure AddPart(AMsg: TIdMessage; const AContentType: string; const AParentPart: Integer);
var
  LPart: TIdText;
begin
  LPart := TIdText.Create(AMsg.MessageParts, nil);
  LPart.ContentType := AContentType;
  LPart.ParentPart := AParentPart;
  if AContentType <> 'multipart/alternative' then begin
    LPart.Body.Text := 'Test';
  end;
end;

procedure SaveMessage(AMsg: TIdMessage);
var
  LStream: TLimitedStream;
begin
  LStream := TLimitedStream.Create;
  try
    AMsg.SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

// returns True if the message is rejected because of an invalid parent
function IsRejected(const AContentTypes: array of string; const AParentParts: array of Integer): Boolean;
var
  LMsg: TIdMessage;
  I: Integer;
begin
  Result := False;
  LMsg := TIdMessage.Create(nil);
  try
    LMsg.ContentType := 'multipart/mixed';
    for I := Low(AContentTypes) to High(AContentTypes) do begin
      AddPart(LMsg, AContentTypes[I], AParentParts[I]);
    end;
    try
      SaveMessage(LMsg);
    except
      on E: EIdMessagePartInvalidParent do begin
        Result := True;
      end;
    end;
  finally
    LMsg.Free;
  end;
end;

procedure TIdTestMessageParts.TestNested;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['multipart/alternative', 'text/plain', 'text/html'], [-1, 0, 0]);
  Assert(not LRejected);
end;

procedure TIdTestMessageParts.TestNestedThenTopLevel;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['multipart/alternative', 'text/plain', 'text/html', 'text/plain'], [-1, 0, 0, -1]);
  Assert(not LRejected);
end;

procedure TIdTestMessageParts.TestPartBeforeParent;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['text/plain', 'text/html', 'multipart/alternative'], [2, 2, -1]);
  Assert(LRejected);
end;

procedure TIdTestMessageParts.TestParentMissing;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['multipart/alternative', 'text/plain', 'text/html'], [-1, 0, 99]);
  Assert(LRejected);
end;

procedure TIdTestMessageParts.TestParentNotMultipart;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['text/plain', 'text/html'], [-1, 0]);
  Assert(LRejected);
end;

procedure TIdTestMessageParts.TestParentAlreadyClosed;
var
  LRejected: Boolean;
begin
  LRejected := IsRejected(['multipart/alternative', 'text/plain', 'text/plain', 'text/html'], [-1, 0, -1, 0]);
  Assert(LRejected);
end;

// the same message can be used again after the error
procedure TIdTestMessageParts.TestSaveAfterFixingParent;
var
  LMsg: TIdMessage;
  LRejected: Boolean;
begin
  LRejected := False;
  LMsg := TIdMessage.Create(nil);
  try
    LMsg.ContentType := 'multipart/mixed';
    AddPart(LMsg, 'multipart/alternative', -1);
    AddPart(LMsg, 'text/plain', 5);
    try
      SaveMessage(LMsg);
    except
      on E: EIdMessagePartInvalidParent do begin
        LRejected := True;
      end;
    end;
    Assert(LRejected);
    LMsg.MessageParts[1].ParentPart := 0;
    SaveMessage(LMsg);
  finally
    LMsg.Free;
  end;
end;

initialization

  TIdTest.RegisterTest(TIdTestMessageParts);

end.
