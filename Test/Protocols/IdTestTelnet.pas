unit IdTestTelnet;

interface

uses
  IdTest,
  IdContext,
  IdTelnet;

type

  // For each ECHO command that the server can send, checks the reply that is sent
  // back (RFC 857), and the event that is triggered.
  TIdTestTelnet = class(TIdTest)
  private
    FCommand: Byte;
    FReply: Byte;
    FReplyOption: Byte;
    FReplied: Boolean;
    FEventCount: Integer;
    FStatus: TIdTelnetCommand;
    procedure ServerExecute(AContext: TIdContext);
    procedure TelnetCommand(Sender: TIdTelnet; Status: TIdTelnetCommand);
    procedure CheckEcho(const ACommand, AExpectedReply: Byte; const AExpectedStatus: TIdTelnetCommand);
  published
    procedure TestWillEcho;
    procedure TestWontEcho;
    procedure TestDoEcho;
    procedure TestDontEcho;
  end;

implementation

uses
  SysUtils,
  IdGlobal,
  IdTCPServer;

procedure TIdTestTelnet.ServerExecute(AContext: TIdContext);
var
  LBytes: TIdBytes;
begin
  SetLength(LBytes, 3);
  LBytes[0] := TNC_IAC;
  LBytes[1] := FCommand;
  LBytes[2] := TNO_ECHO;
  AContext.Connection.IOHandler.Write(LBytes);

  LBytes := nil;
  AContext.Connection.IOHandler.ReadTimeout := 5000;
  AContext.Connection.IOHandler.ReadBytes(LBytes, 3);
  FReply := LBytes[1];
  FReplyOption := LBytes[2];
  FReplied := True;
  AContext.Connection.Disconnect;
end;

procedure TIdTestTelnet.TelnetCommand(Sender: TIdTelnet; Status: TIdTelnetCommand);
begin
  Inc(FEventCount);
  FStatus := Status;
end;

procedure TIdTestTelnet.CheckEcho(const ACommand, AExpectedReply: Byte;
  const AExpectedStatus: TIdTelnetCommand);
var
  LServer: TIdTCPServer;
  LClient: TIdTelnet;
  I: Integer;
begin
  FCommand := ACommand;
  FReplied := False;
  FEventCount := 0;

  LServer := TIdTCPServer.Create(nil);
  try
    LServer.Bindings.Add.SetBinding('127.0.0.1', 0);
    LServer.OnExecute := ServerExecute;
    LServer.Active := True;

    LClient := TIdTelnet.Create(nil);
    try
      LClient.Host := '127.0.0.1';
      LClient.Port := LServer.Bindings[0].Port;
      LClient.ThreadedEvent := True;
      LClient.OnTelnetCommand := TelnetCommand;
      LClient.Connect;
      // the event is triggered before the reply is sent
      for I := 1 to 500 do begin
        if FReplied then begin
          Break;
        end;
        IndySleep(10);
      end;
    finally
      FreeAndNil(LClient);
    end;
  finally
    FreeAndNil(LServer);
  end;

  Assert(FReplied);
  Assert(FReply = AExpectedReply);
  Assert(FReplyOption = TNO_ECHO);
  Assert(FEventCount = 1);
  Assert(FStatus = AExpectedStatus);
end;

// the server will echo, so don't display what is sent
procedure TIdTestTelnet.TestWillEcho;
begin
  CheckEcho(TNC_WILL, TNC_DO, tncNoLocalEcho);
end;

// the server will not echo, so display what is sent
procedure TIdTestTelnet.TestWontEcho;
begin
  CheckEcho(TNC_WONT, TNC_DONT, tncLocalEcho);
end;

// the server wants what it sends to be echoed back to it
procedure TIdTestTelnet.TestDoEcho;
begin
  CheckEcho(TNC_DO, TNC_WILL, tncEcho);
end;

// the server does not want what it sends to be echoed back to it
procedure TIdTestTelnet.TestDontEcho;
begin
  CheckEcho(TNC_DONT, TNC_WONT, tncLocalEcho);
end;

initialization

  TIdTest.RegisterTest(TIdTestTelnet);

end.
