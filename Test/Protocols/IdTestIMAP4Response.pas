unit IdTestIMAP4Response;

interface

uses
  IdTest,
  IdContext,
  IdTCPServer,
  IdIMAP4;

type

  // Checks how TIdIMAP4 parses responses that have literals in them, ie:
  //   BODY[HEADER.FIELDS (SUBJECT)] {n}
  // followed by n characters
  TIdTestIMAP4Response = class(TIdTest)
  private
    FResponse: string;
    FServer: TIdTCPServer;
    FClient: TIdIMAP4;
    procedure ServerConnect(AContext: TIdContext);
    procedure ServerExecute(AContext: TIdContext);
    procedure CheckValue(const AField, AResponse, AExpected: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestHeaderFields;
    procedure TestValueWithSpecialChars;
    procedure TestNonLiteralValues;
    procedure TestEnvelope;
    procedure TestMailBoxNames;
    procedure TestStatusName;
    procedure TestStructureFileName;
  end;

implementation

uses
  Classes,
  SysUtils,
  IdExplicitTLSClientServerBase,
  IdGlobal,
  IdMailBox,
  IdMessage;

function Literal(const AText: string): string;
begin
  Result := '{' + IntToStr(Length(AText)) + '}' + EOL + AText;
end;

procedure TIdTestIMAP4Response.ServerConnect(AContext: TIdContext);
begin
  AContext.Connection.IOHandler.WriteLn('* OK ready');
end;

procedure TIdTestIMAP4Response.ServerExecute(AContext: TIdContext);
var
  LLine, LTag: string;
begin
  LLine := AContext.Connection.IOHandler.ReadLn;
  LTag := Fetch(LLine);
  if TextStartsWith(LLine, 'CAPABILITY') then begin
    AContext.Connection.IOHandler.WriteLn('* CAPABILITY IMAP4rev1');
  end
  else if TextStartsWith(LLine, 'UID FETCH') or TextStartsWith(LLine, 'LIST') or
    TextStartsWith(LLine, 'STATUS') then
  begin
    AContext.Connection.IOHandler.Write(FResponse);
  end;
  AContext.Connection.IOHandler.WriteLn(LTag + ' OK completed');
end;

procedure TIdTestIMAP4Response.SetUp;
begin
  inherited SetUp;
  FServer := TIdTCPServer.Create(nil);
  FServer.OnConnect := ServerConnect;
  FServer.OnExecute := ServerExecute;
  FServer.Bindings.Add.SetBinding('127.0.0.1', 0);
  FServer.Active := True;
  FClient := TIdIMAP4.Create(nil);
  FClient.Host := '127.0.0.1';
  FClient.Port := FServer.Bindings[0].Port;
  FClient.UseTLS := utNoTLSSupport;
  FClient.ReadTimeout := 5000;
  FClient.Username := 'user';
  FClient.Password := 'password';
  FClient.Connect;
  FClient.SelectMailBox('INBOX');
end;

procedure TIdTestIMAP4Response.TearDown;
begin
  FreeAndNil(FClient);
  FreeAndNil(FServer);
  inherited TearDown;
end;

procedure TIdTestIMAP4Response.CheckValue(const AField, AResponse, AExpected: string);
var
  LResult: Boolean;
  LValue: string;
begin
  FResponse := '* 1 FETCH (' + AResponse + ')' + EOL;
  LResult := FClient.UIDRetrieveValue('10990', AField, LValue);
  CheckTrue(LResult, 'Not found: ' + AResponse);
  CheckEquals(AExpected, LValue, AResponse);
end;

procedure TIdTestIMAP4Response.TestHeaderFields;
const
  cField = 'BODY[HEADER.FIELDS (MESSAGE-ID)]';
  cValue = 'Message-ID: <1234@domain.example>' + EOL + EOL;
begin
  CheckValue(cField, 'FLAGS (\Answered \Seen) UID 10990 ' + cField + ' ' + Literal(cValue), cValue);
  CheckValue(cField, cField + ' ' + Literal(cValue) + ' UID 10990', cValue);
  CheckValue(cField, cField + ' ' + Literal(''), '');
end;

procedure TIdTestIMAP4Response.TestValueWithSpecialChars;
const
  cValue = 'Subject: Say "hi" (to\from "A") [x UID FLAGS y' + EOL + EOL;
begin
  CheckValue('BODY[HEADER.FIELDS (SUBJECT)]', 'UID 10990 BODY[HEADER.FIELDS (SUBJECT)] ' + Literal(cValue), cValue);
  CheckValue('RFC822.HEADER', 'UID 10990 RFC822.HEADER ' + Literal(cValue), cValue);
  CheckValue('BODY[TEXT]', 'UID 10990 BODY[TEXT] ' + Literal(cValue), cValue);
end;

procedure TIdTestIMAP4Response.TestNonLiteralValues;
begin
  CheckValue('BODY[HEADER.FIELDS (SUBJECT)]', 'UID 10990 BODY[HEADER.FIELDS (SUBJECT)] "Subject: a \"b\" (c)"',
    'Subject: a "b" (c)');
  CheckValue('RFC822.SIZE', 'UID 10990 RFC822.SIZE 345', '345');
  CheckValue('FLAGS', 'UID 10990 FLAGS (\Seen)', '\Seen');
end;

procedure TIdTestIMAP4Response.TestEnvelope;
var
  LMsg: TIdMessage;
  LResult: Boolean;
begin
  FResponse := '* 1 FETCH (UID 10990 ENVELOPE ("Mon, 7 Feb 1994 21:52:25 -0800" ' + Literal('The subject :) x') +
    ' ((' + Literal('Some Guy') + ' NIL "someguy" "domain.example")) NIL NIL NIL NIL NIL NIL "<1@domain.example>"))' + EOL;
  LMsg := TIdMessage.Create(nil);
  try
    LResult := FClient.UIDRetrieveEnvelope('10990', LMsg);
    CheckTrue(LResult);
    CheckEquals('The subject :) x', LMsg.Subject);
    CheckEquals('Some Guy', LMsg.From.Name);
    CheckEquals('someguy@domain.example', LMsg.From.Address);
    CheckEquals('<1@domain.example>', LMsg.MsgId);
  finally
    FreeAndNil(LMsg);
  end;
end;

procedure TIdTestIMAP4Response.TestMailBoxNames;
var
  LNames: TStringList;
  LResult: Boolean;
begin
  FResponse := '* LIST () "/" INBOX' + EOL +
    '* LIST () "/" [Gmail]/Spam' + EOL +
    '* LIST () "/" "[Gmail]/All Mail"' + EOL +
    '* LIST () "/" ' + Literal('a "b" (c)') + EOL;
  LNames := TStringList.Create;
  try
    LResult := FClient.ListMailBoxes(LNames);
    CheckTrue(LResult);
    CheckEquals(4, LNames.Count);
    CheckEquals('INBOX', LNames[0]);
    CheckEquals('[Gmail]/Spam', LNames[1]);
    CheckEquals('[Gmail]/All Mail', LNames[2]);
    CheckEquals('a "b" (c)', LNames[3]);
  finally
    FreeAndNil(LNames);
  end;
end;

procedure TIdTestIMAP4Response.TestStatusName;

  procedure CheckStatus(const AResponse, AExpected: string);
  var
    LMailBox: TIdMailBox;
    LResult: Boolean;
  begin
    FResponse := '* STATUS ' + AResponse + ' (MESSAGES 231 UIDNEXT 44292)' + EOL;
    LMailBox := TIdMailBox.Create(nil);
    try
      LResult := FClient.StatusMailBox(AExpected, LMailBox);
      CheckTrue(LResult, AResponse);
      CheckEquals(AExpected, LMailBox.Name, AResponse);
      CheckEquals(231, LMailBox.TotalMsgs, AResponse);
      CheckEquals('44292', LMailBox.UIDNext, AResponse);
    finally
      FreeAndNil(LMailBox);
    end;
  end;

begin
  CheckStatus('INBOX', 'INBOX');
  CheckStatus('"My Box"', 'My Box');
  CheckStatus(Literal('My (old) Box'), 'My (old) Box');
end;

procedure TIdTestIMAP4Response.TestStructureFileName;
var
  LParts: TIdImapMessageParts;
  LResult: Boolean;
begin
  FResponse := '* 1 FETCH (UID 10990 BODYSTRUCTURE ("APPLICATION" "PDF" ("NAME" ' + Literal('my file.pdf') +
    ') NIL NIL "BASE64" 4554))' + EOL;
  LParts := TIdImapMessageParts.Create(nil);
  try
    LResult := FClient.UIDRetrieveStructure('10990', LParts);
    CheckTrue(LResult);
    CheckEquals(1, LParts.Count);
    CheckEquals('my file.pdf', LParts[0].FileName);
    CheckEquals(4554, LParts[0].Size);
  finally
    FreeAndNil(LParts);
  end;
end;

initialization

  TIdTest.RegisterTest(TIdTestIMAP4Response);

end.
