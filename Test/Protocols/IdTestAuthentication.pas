unit IdTestAuthentication;

interface

uses
  IdTest;

type

  TIdTestAuthentication = class(TIdTest)
  published
    procedure TestBasicBlank;
    procedure TestBasicCredentials;
    procedure TestRequestHeader;
    procedure TestProxyHeader;
  end;

implementation

uses
  SysUtils,
  IdAuthentication,
  IdHeaderList,
  IdGlobalProtocols,
  IdHTTPHeaderInfo;

type
  TIdRequestHeaderInfoAccess = class(TIdRequestHeaderInfo)
  end;

function BasicAuth(const AUsername, APassword: string): string;
var
  LAuth: TIdBasicAuthentication;
begin
  LAuth := TIdBasicAuthentication.Create;
  try
    LAuth.Username := AUsername;
    LAuth.Password := APassword;
    Result := LAuth.Authentication;
  finally
    LAuth.Free;
  end;
end;

function RequestHeader(const AUsername, APassword: string): string;
var
  LRequest: TIdRequestHeaderInfo;
begin
  LRequest := TIdRequestHeaderInfo.Create(nil);
  try
    LRequest.BasicAuthentication := True;
    LRequest.Username := AUsername;
    LRequest.Password := APassword;
    TIdRequestHeaderInfoAccess(LRequest).SetHeaders;
    Result := LRequest.RawHeaders.Values['Authorization'];
  finally
    LRequest.Free;
  end;
end;

function ProxyHeader(const AUsername, APassword: string): string;
var
  LProxy: TIdProxyConnectionInfo;
  LHeaders: TIdHeaderList;
begin
  LProxy := TIdProxyConnectionInfo.Create;
  try
    LHeaders := TIdHeaderList.Create(QuoteHTTP);
    try
      LProxy.BasicAuthentication := True;
      LProxy.ProxyUsername := AUsername;
      LProxy.ProxyPassword := APassword;
      LProxy.SetHeaders(LHeaders);
      Result := LHeaders.Values['Proxy-Authorization'];
    finally
      LHeaders.Free;
    end;
  finally
    LProxy.Free;
  end;
end;

procedure TIdTestAuthentication.TestBasicBlank;
var
  LValue: string;
begin
  LValue := BasicAuth('', '');
  Assert(LValue = '');
end;

procedure TIdTestAuthentication.TestBasicCredentials;
var
  LValue: string;
begin
  LValue := BasicAuth('user', 'pass');
  Assert(LValue = 'Basic dXNlcjpwYXNz');
  // only one of the values is blank
  LValue := BasicAuth('user', '');
  Assert(LValue = 'Basic dXNlcjo=');
  LValue := BasicAuth('', 'pass');
  Assert(LValue = 'Basic OnBhc3M=');
end;

procedure TIdTestAuthentication.TestRequestHeader;
var
  LValue: string;
begin
  LValue := RequestHeader('', '');
  Assert(LValue = '');
  LValue := RequestHeader('user', 'pass');
  Assert(LValue = 'Basic dXNlcjpwYXNz');
end;

procedure TIdTestAuthentication.TestProxyHeader;
var
  LValue: string;
begin
  LValue := ProxyHeader('', '');
  Assert(LValue = '');
  LValue := ProxyHeader('user', 'pass');
  Assert(LValue = 'Basic dXNlcjpwYXNz');
end;

initialization

  TIdTest.RegisterTest(TIdTestAuthentication);

end.
