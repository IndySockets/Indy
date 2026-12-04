unit IdTestTCPServerShutdown;

{
  Regression tests for TIdCustomTCPServer shutdown ordering.

  Verifies that TIdCustomTCPServer.Shutdown (Active := False, also called at
  the beginning of TIdCustomTCPServer.Destroy) does not return before:
    1. TIdContext.Destroy (and its owned TIdTCPConnection / TIdIOHandler) has
       completed, and
    2. the worker TIdThreadWithTask instance has been joined and destroyed.

  All tests run over IPv4 loopback on an ephemeral port (127.0.0.1:0) with
  bounded synchronization waits and no fixed Sleep calls. On failure paths, the
  server instance is kept alive until worker teardown is confirmed so that a
  regression reports an assertion failure without accessing freed memory.
}

interface

{$I IdCompilerDefines.inc}

uses
  Classes,
  SysUtils,
  SyncObjs,
  IdContext,
  IdCustomTCPServer,
  IdGlobal,
  IdSchedulerOfThread,
  IdSchedulerOfThreadDefault,
  IdSchedulerOfThreadPool,
  IdSocketHandle,
  IdTask,
  IdTCPClient,
  IdTCPConnection,
  IdTCPServer,
  IdTest,
  IdThread,
  IdYarn;

type
  TIdTestTCPServerShutdown = class(TIdTest)
  private
    procedure RunShutdownOrderingCase(AUseThreadPool: Boolean);
  published
    // Verifies context and worker thread destruction complete before shutdown
    // returns when using TIdSchedulerOfThreadDefault.
    procedure TestShutdownDefaultScheduler;
    // Verifies context and worker thread destruction complete before shutdown
    // returns when using TIdSchedulerOfThreadPool (PoolSize = 2).
    procedure TestShutdownThreadPoolScheduler;
    // Verifies opportunistic reaping and clean shutdown across a burst of
    // short-lived sequential connections.
    procedure TestShutdownSequentialBurst;
  end;

implementation

const
  cWaitTimeoutMs = 5000;
  cBurstCount = 8;

type
  {
    Test-owned synchronization and event-ordering observer that outlives both
    the server and connection worker threads. Worker callbacks touch only this
    observer and never dereference the server or its context list during cleanup.
  }
  TShutdownObserver = class
  private
    FLock: TCriticalSection;
    FSeq: Integer;
    FContextDestroyExitSeq: Integer;
    FThreadDestroyExitSeq: Integer;
    FShutdownReturnedSeq: Integer;
    FContextCreatedEvent: TEvent;
    FWorkerCleanupDoneEvent: TEvent;
    FOwnerReadyForShutdownEvent: TEvent;
    FContextDestroyedEvent: TEvent;
    FThreadDestroyedEvent: TEvent;
  public
    constructor Create;
    destructor Destroy; override;
    procedure MarkContextCreated;
    procedure MarkContextDestroyExit;
    procedure MarkThreadDestroyExit;
    procedure MarkShutdownReturned;
    // Signals that the worker has exited TIdThread.Cleanup (where FYarn was
    // removed from ActiveYarns) and waits briefly for the owner thread to enter
    // shutdown. OwnerReadyForShutdownEvent is always set before Active := False
    // is invoked, so this handshake cannot deadlock fixed or unfixed code.
    function SyncAfterYarnCleanup: Boolean;
    function ContextCleanedBeforeShutdown: Boolean;
    function ThreadDestroyedBeforeShutdown: Boolean;
    property ContextCreatedEvent: TEvent read FContextCreatedEvent;
    property WorkerCleanupDoneEvent: TEvent read FWorkerCleanupDoneEvent;
    property OwnerReadyForShutdownEvent: TEvent read FOwnerReadyForShutdownEvent;
    property ContextDestroyedEvent: TEvent read FContextDestroyedEvent;
    property ThreadDestroyedEvent: TEvent read FThreadDestroyedEvent;
  end;

  {
    Instrumented server context that records when inherited TIdContext.Destroy
    has completed.
  }
  TInstrumentedContext = class(TIdServerContext)
  private
    FObserver: TShutdownObserver;
  public
    constructor Create(AConnection: TIdTCPConnection; AYarn: TIdYarn;
      AList: TIdContextThreadList = nil); override;
    destructor Destroy; override;
  end;

  {
    Instrumented worker thread that coordinates the post-Cleanup() handshake
    for connection workers (ignoring unstarted pre-acquired listener yarns) and
    records when inherited TIdThreadWithTask.Destroy has completed.
  }
  TInstrumentedWorkerThread = class(TIdThreadWithTask)
  private
    FObserver: TShutdownObserver;
    FIsConnectionWorker: Boolean;
  protected
    procedure BeforeRun; override;
    procedure Cleanup; override;
  public
    constructor Create(ATask: TIdTask = nil; const AName: string = ''); override;
    destructor Destroy; override;
  end;

  TServerEchoHandler = class
  public
    procedure HandleExecute(AContext: TIdContext);
  end;

var
  GCurrentObserver: TShutdownObserver = nil;

{ TShutdownObserver }

constructor TShutdownObserver.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FContextCreatedEvent := TEvent.Create(nil, True, False, '');
  FWorkerCleanupDoneEvent := TEvent.Create(nil, True, False, '');
  FOwnerReadyForShutdownEvent := TEvent.Create(nil, True, False, '');
  FContextDestroyedEvent := TEvent.Create(nil, True, False, '');
  FThreadDestroyedEvent := TEvent.Create(nil, True, False, '');
end;

destructor TShutdownObserver.Destroy;
begin
  FreeAndNil(FThreadDestroyedEvent);
  FreeAndNil(FContextDestroyedEvent);
  FreeAndNil(FOwnerReadyForShutdownEvent);
  FreeAndNil(FWorkerCleanupDoneEvent);
  FreeAndNil(FContextCreatedEvent);
  FreeAndNil(FLock);
  inherited Destroy;
end;

procedure TShutdownObserver.MarkContextCreated;
begin
  FContextCreatedEvent.SetEvent;
end;

procedure TShutdownObserver.MarkContextDestroyExit;
begin
  FLock.Enter;
  try
    Inc(FSeq);
    FContextDestroyExitSeq := FSeq;
  finally
    FLock.Leave;
  end;
  FContextDestroyedEvent.SetEvent;
end;

procedure TShutdownObserver.MarkThreadDestroyExit;
begin
  FLock.Enter;
  try
    Inc(FSeq);
    FThreadDestroyExitSeq := FSeq;
  finally
    FLock.Leave;
  end;
  FThreadDestroyedEvent.SetEvent;
end;

procedure TShutdownObserver.MarkShutdownReturned;
begin
  FLock.Enter;
  try
    Inc(FSeq);
    FShutdownReturnedSeq := FSeq;
  finally
    FLock.Leave;
  end;
end;

function TShutdownObserver.SyncAfterYarnCleanup: Boolean;
begin
  FWorkerCleanupDoneEvent.SetEvent;
  Result := (FOwnerReadyForShutdownEvent.WaitFor(cWaitTimeoutMs) = wrSignaled);
end;

function TShutdownObserver.ContextCleanedBeforeShutdown: Boolean;
begin
  FLock.Enter;
  try
    Result := (FContextDestroyExitSeq > 0) and
      (FShutdownReturnedSeq > 0) and
      (FContextDestroyExitSeq < FShutdownReturnedSeq);
  finally
    FLock.Leave;
  end;
end;

function TShutdownObserver.ThreadDestroyedBeforeShutdown: Boolean;
begin
  FLock.Enter;
  try
    Result := (FThreadDestroyExitSeq > 0) and
      (FShutdownReturnedSeq > 0) and
      (FThreadDestroyExitSeq < FShutdownReturnedSeq);
  finally
    FLock.Leave;
  end;
end;

{ TInstrumentedContext }

constructor TInstrumentedContext.Create(AConnection: TIdTCPConnection;
  AYarn: TIdYarn; AList: TIdContextThreadList);
begin
  inherited Create(AConnection, AYarn, AList);
  FObserver := GCurrentObserver;
  if Assigned(FObserver) then
    FObserver.MarkContextCreated;
end;

destructor TInstrumentedContext.Destroy;
begin
  inherited Destroy;
  if Assigned(FObserver) then
    FObserver.MarkContextDestroyExit;
end;

{ TInstrumentedWorkerThread }

constructor TInstrumentedWorkerThread.Create(ATask: TIdTask; const AName: string);
begin
  inherited Create(ATask, AName);
  FObserver := GCurrentObserver;
end;

procedure TInstrumentedWorkerThread.BeforeRun;
begin
  FIsConnectionWorker := True;
  inherited BeforeRun;
end;

procedure TInstrumentedWorkerThread.Cleanup;
begin
  inherited Cleanup;
  if FIsConnectionWorker and Assigned(FObserver) then
    FObserver.SyncAfterYarnCleanup;
end;

destructor TInstrumentedWorkerThread.Destroy;
begin
  inherited Destroy;
  if FIsConnectionWorker and Assigned(FObserver) then
    FObserver.MarkThreadDestroyExit;
end;

{ TServerEchoHandler }

procedure TServerEchoHandler.HandleExecute(AContext: TIdContext);
var
  LLine: string;
begin
  LLine := AContext.Connection.IOHandler.ReadLn;
  if LLine = 'PING' then
    AContext.Connection.IOHandler.WriteLn('PONG');
end;

{ TIdTestTCPServerShutdown }

procedure TIdTestTCPServerShutdown.RunShutdownOrderingCase(AUseThreadPool: Boolean);
var
  LObserver: TShutdownObserver;
  LHandler: TServerEchoHandler;
  LServer: TIdTCPServer;
  LScheduler: TIdSchedulerOfThread;
  LPool: TIdSchedulerOfThreadPool;
  LBinding: TIdSocketHandle;
  LClient: TIdTCPClient;
  LPort: TIdPort;
  LReply: string;
  LWaitRes: TWaitResult;
  LContextCreated: Boolean;
  LWorkerFinished: Boolean;
  LContextOk: Boolean;
  LThreadOk: Boolean;
begin
  LContextCreated := False;
  LWorkerFinished := True;

  LObserver := TShutdownObserver.Create;
  LHandler := TServerEchoHandler.Create;
  LServer := TIdTCPServer.Create(nil);
  if AUseThreadPool then
  begin
    LPool := TIdSchedulerOfThreadPool.Create(nil);
    LPool.PoolSize := 2;
    LScheduler := LPool;
  end
  else
    LScheduler := TIdSchedulerOfThreadDefault.Create(nil);

  GCurrentObserver := LObserver;
  try
    try
      LScheduler.ThreadClass := TInstrumentedWorkerThread;
      LServer.Scheduler := LScheduler;
      LServer.ContextClass := TInstrumentedContext;
      LServer.OnExecute := LHandler.HandleExecute;

      // Bind IPv4 loopback on an ephemeral port so no fixed port is required.
      LBinding := LServer.Bindings.Add;
      LBinding.IP := '127.0.0.1';
      LBinding.Port := 0;
      LBinding.IPVersion := Id_IPv4;
      LServer.Active := True;

      LPort := LServer.Bindings[0].Port;
      Assert(LPort > 0, 'Server did not bind to an ephemeral port');

      LClient := TIdTCPClient.Create(nil);
      try
        LClient.Host := '127.0.0.1';
        LClient.Port := LPort;
        LClient.IPVersion := Id_IPv4;
        LClient.ConnectTimeout := cWaitTimeoutMs;
        LClient.ReadTimeout := cWaitTimeoutMs;

        // Connect and exchange one message to confirm the worker thread started.
        LClient.Connect;
        LWaitRes := LObserver.ContextCreatedEvent.WaitFor(cWaitTimeoutMs);
        Assert(LWaitRes = wrSignaled, 'Timed out waiting for server context creation');
        LContextCreated := True;

        LClient.IOHandler.WriteLn('PING');
        LReply := LClient.IOHandler.ReadLn;
        Assert(LReply = 'PONG', 'Unexpected server reply: ' + LReply);

        // Stop accepting new connections so listener teardown does not obscure
        // connection worker teardown during server shutdown.
        LServer.StopListening;
        LClient.Disconnect;
      finally
        FreeAndNil(LClient);
      end;

      // Wait until the worker exits Cleanup() (where FYarn leaves ActiveYarns).
      LWaitRes := LObserver.WorkerCleanupDoneEvent.WaitFor(cWaitTimeoutMs);
      Assert(LWaitRes = wrSignaled, 'Timed out waiting for worker Cleanup()');

      // Release the worker and immediately shut down the server.
      LObserver.OwnerReadyForShutdownEvent.SetEvent;
      LServer.Active := False;
      LObserver.MarkShutdownReturned;

      LContextOk := LObserver.ContextCleanedBeforeShutdown;
      LThreadOk := LObserver.ThreadDestroyedBeforeShutdown;
    finally
      // Unblock the worker on any early-exit path and keep LServer/LScheduler
      // alive until worker destruction completes so freed memory is never read.
      LObserver.OwnerReadyForShutdownEvent.SetEvent;
      if LContextCreated then
      begin
        LWorkerFinished :=
          (LObserver.ContextDestroyedEvent.WaitFor(cWaitTimeoutMs) = wrSignaled) and
          (LObserver.ThreadDestroyedEvent.WaitFor(cWaitTimeoutMs) = wrSignaled);
      end;

      GCurrentObserver := nil;
      if LWorkerFinished then
      begin
        if LServer.Active then
          LServer.Active := False;
        FreeAndNil(LServer);
        FreeAndNil(LScheduler);
      end;
      FreeAndNil(LHandler);
    end;

    Assert(LWorkerFinished, 'Timed out waiting for worker context/thread destruction');
    Assert(LContextOk, 'Server shutdown returned before TIdContext.Destroy completed');
    Assert(LThreadOk, 'Server shutdown returned before TIdThreadWithTask.Destroy completed');
  finally
    if LWorkerFinished then
      FreeAndNil(LObserver);
  end;
end;

procedure TIdTestTCPServerShutdown.TestShutdownDefaultScheduler;
begin
  RunShutdownOrderingCase(False);
end;

procedure TIdTestTCPServerShutdown.TestShutdownThreadPoolScheduler;
begin
  RunShutdownOrderingCase(True);
end;

procedure TIdTestTCPServerShutdown.TestShutdownSequentialBurst;
var
  LHandler: TServerEchoHandler;
  LServer: TIdTCPServer;
  LBinding: TIdSocketHandle;
  LClient: TIdTCPClient;
  LPort: TIdPort;
  LReply: string;
  I: Integer;
begin
  GCurrentObserver := nil;
  LHandler := TServerEchoHandler.Create;
  LServer := TIdTCPServer.Create(nil);
  try
    LServer.OnExecute := LHandler.HandleExecute;
    LBinding := LServer.Bindings.Add;
    LBinding.IP := '127.0.0.1';
    LBinding.Port := 0;
    LBinding.IPVersion := Id_IPv4;
    LServer.Active := True;

    LPort := LServer.Bindings[0].Port;
    Assert(LPort > 0, 'Server did not bind to an ephemeral port');

    // Run multiple sequential connections to exercise opportunistic reaping in
    // AcquireYarn/ReleaseThread followed by full join on shutdown.
    for I := 1 to cBurstCount do
    begin
      LClient := TIdTCPClient.Create(nil);
      try
        LClient.Host := '127.0.0.1';
        LClient.Port := LPort;
        LClient.IPVersion := Id_IPv4;
        LClient.ConnectTimeout := cWaitTimeoutMs;
        LClient.ReadTimeout := cWaitTimeoutMs;
        LClient.Connect;
        LClient.IOHandler.WriteLn('PING');
        LReply := LClient.IOHandler.ReadLn;
        Assert(LReply = 'PONG', 'Unexpected reply on burst connection');
        LClient.Disconnect;
      finally
        FreeAndNil(LClient);
      end;
    end;

    LServer.Active := False;
  finally
    FreeAndNil(LServer);
    FreeAndNil(LHandler);
  end;
end;

initialization
  TIdTest.RegisterTest(TIdTestTCPServerShutdown);

end.
