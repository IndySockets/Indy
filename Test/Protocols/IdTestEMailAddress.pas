unit IdTestEMailAddress;

interface

uses
  IdTest;

type

  TIdTestEMailAddress = class(TIdTest)
  private
    // AText is what the parsed address must be written back as. Parsing that
    // again must give the same name and address.
    procedure CheckAddress(const AInput, AName, AAddress, AText: string);
  published
    procedure TestEscapedName;
    procedure TestQuotedUsername;
    procedure TestQuotesInComment;
    procedure TestUnescapedQuotesInName;
    procedure TestUnescapedBackslashInName;
    procedure TestOldStyle;
    procedure TestUnterminated;
    procedure TestList;
  end;

implementation

uses
  SysUtils,
  IdEMailAddress;

procedure TIdTestEMailAddress.CheckAddress(const AInput, AName, AAddress, AText: string);
var
  LItem: TIdEMailAddressItem;
begin
  LItem := TIdEMailAddressItem.Create(nil);
  try
    LItem.Text := AInput;
    CheckEquals(AName, LItem.Name, 'Name of ' + AInput);
    CheckEquals(AAddress, LItem.Address, 'Address of ' + AInput);
    CheckEquals(AText, LItem.Text, 'Text of ' + AInput);
    LItem.Text := AText;
    CheckEquals(AName, LItem.Name, 'Name of ' + AText);
    CheckEquals(AAddress, LItem.Address, 'Address of ' + AText);
  finally
    FreeAndNil(LItem);
  end;
end;

procedure TIdTestEMailAddress.TestEscapedName;
begin
  CheckAddress('"Sm\"art\"POP@JAM" <smart@pop.example>', 'Sm"art"POP@JAM', 'smart@pop.example',
    '"Sm\"art\"POP@JAM" <smart@pop.example>');
  CheckAddress('"This is \\" <this@another.example>', 'This is \', 'this@another.example',
    '"This is \\" <this@another.example>');
  CheckAddress('"This is \" \\" <this@another.example>', 'This is " \', 'this@another.example',
    '"This is \" \\" <this@another.example>');
  CheckAddress('"\"One\"" <one@regal.example>', '"One"', 'one@regal.example',
    '"\"One\"" <one@regal.example>');
end;

procedure TIdTestEMailAddress.TestQuotedUsername;
begin
  CheckAddress('"name" <"user"@domain.example>', 'name', 'user@domain.example',
    'name <user@domain.example>');
  CheckAddress('<"Some Guy"@domain.example>', '', 'Some Guy@domain.example',
    '<"Some Guy"@domain.example>');
  CheckAddress('"A \"B\"" <"c \"d\""@domain.example>', 'A "B"', 'c "d"@domain.example',
    '"A \"B\"" <"c \"d\""@domain.example>');
end;

procedure TIdTestEMailAddress.TestQuotesInComment;
begin
  CheckAddress('"Some Guy" (say "hi") <someguy@domain.example>', 'Some Guy', 'someguy@domain.example',
    'Some Guy <someguy@domain.example>');
  CheckAddress('"Some Guy" (a (nested) and \(escaped\) comment) <someguy@domain.example>', 'Some Guy',
    'someguy@domain.example', 'Some Guy <someguy@domain.example>');
end;

procedure TIdTestEMailAddress.TestUnescapedQuotesInName;
begin
  // not valid, but TIdMessage can produce it when it decodes a header
  CheckAddress('"This is "my" name" <address@domain.example>', 'This is "my" name', 'address@domain.example',
    '"This is \"my\" name" <address@domain.example>');
  CheckAddress('"Robert "Bob" (Sales)" <bob@domain.example>', 'Robert "Bob" (Sales)', 'bob@domain.example',
    '"Robert \"Bob\" (Sales)" <bob@domain.example>');
end;

procedure TIdTestEMailAddress.TestUnescapedBackslashInName;
begin
  CheckAddress('"DOMAIN\user" <user@domain.example>', 'DOMAIN\user', 'user@domain.example',
    '"DOMAIN\\user" <user@domain.example>');
end;

procedure TIdTestEMailAddress.TestOldStyle;
begin
  CheckAddress('"Some Guy" someguy@domain.example', 'Some Guy', 'someguy@domain.example',
    'Some Guy <someguy@domain.example>');
end;

procedure TIdTestEMailAddress.TestUnterminated;
begin
  CheckAddress('"abc\', '', '', '');
  CheckAddress('"abc <someguy@domain.example>', '', '', '');
end;

procedure TIdTestEMailAddress.TestList;
var
  LList: TIdEMailAddressList;
begin
  LList := TIdEMailAddressList.Create(nil);
  try
    LList.EMailAddresses := '"A, \"B\"" <"c, d"@domain.example>, "E \\" <e@domain.example>';
    CheckEquals(2, LList.Count);
    CheckEquals('A, "B"', LList[0].Name);
    CheckEquals('c, d@domain.example', LList[0].Address);
    CheckEquals('E \', LList[1].Name);
    CheckEquals('e@domain.example', LList[1].Address);
  finally
    FreeAndNil(LList);
  end;
end;

initialization

  TIdTest.RegisterTest(TIdTestEMailAddress);

end.
