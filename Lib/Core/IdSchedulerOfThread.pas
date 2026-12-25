{
  $Project$
  $Workfile$
  $Revision$
  $DateUTC$
  $Id$

  This file is part of the Indy (Internet Direct) project, and is offered
  under the dual-licensing agreement described on the Indy website.
  (http://www.indyproject.org/)

  Copyright:
   (c) 1993-2005, Chad Z. Hower and the Indy Pit Crew. All rights reserved.
}
{
  $Log$
}
{
  Rev 1.32    3/23/2005 8:20:18 AM  JPMugaas
  Temp fix for a double-free problem causing an AV.  I will explain on Core.

  Rev 1.31    6/11/2004 8:48:32 AM  DSiders
  Added "Do not Localize" comments.

  Rev 1.30    2004.03.01 5:12:38 PM  czhower
  -Bug fix for shutdown of servers when connections still existed (AV)
  -Implicit HELP support in CMDserver
  -Several command handler bugs
  -Additional command handler functionality.

  Rev 1.29    2004.02.03 4:17:04 PM  czhower
  For unit name changes.

  Rev 1.28    2004.01.22 5:59:14 PM  czhower
  IdCriticalSection

  Rev 1.27    2004.01.20 10:03:32 PM  czhower
  InitComponent

  Rev 1.26    6/11/2003 8:28:42 PM  GGrieve
  remove wrong call to inherited StartYarn

  Rev 1.25    2003.10.24 12:59:18 PM  czhower
  Name change

  Rev 1.24    2003.10.21 12:19:00 AM  czhower
  TIdTask support and fiber bug fixes.

  Rev 1.23    10/15/2003 8:35:30 PM  DSiders
  Added resource string for exception raised in TIdSchedulerOfThread.NewYarn.

  Rev 1.22    2003.10.14 11:18:10 PM  czhower
  Fix for AV on shutdown and other bugs

  Rev 1.21    2003.10.11 5:49:32 PM  czhower
  -VCL fixes for servers
  -Chain suport for servers (Super core)
  -Scheduler upgrades
  -Full yarn support

  Rev 1.20    2003.09.19 10:11:18 PM  czhower
  Next stage of fiber support in servers.

  Rev 1.19    2003.09.19 11:54:30 AM  czhower
  -Completed more features necessary for servers
  -Fixed some bugs

  Rev 1.18    2003.09.18 4:43:18 PM  czhower
  -Removed IdBaseThread
  -Threads now have default names

  Rev 1.17    2003.09.18 4:10:26 PM  czhower
  Preliminary changes for Yarn support.

  Rev 1.16    2003.07.17 1:08:04 PM  czhower
  Fixed warning

  Rev 1.15    7/6/2003 8:04:06 PM  BGooijen
  Renamed IdScheduler* to IdSchedulerOf*

  Rev 1.14    7/5/2003 11:49:06 PM  BGooijen
  Cleaned up and fixed av in threadpool

  Rev 1.13    2003.06.30 9:39:44 PM  czhower
  Comments and small change.

  Rev 1.12    6/25/2003 3:54:02 PM  BGooijen
  Destructor waits now until all threads are terminated

  Rev 1.11    2003.06.25 4:27:02 PM  czhower
  Fixed some formatting and fixed one line ifs.

  Rev 1.10    4/11/2003 6:35:28 PM  BGooijen

  Rev 1.9    3/27/2003 5:17:22 PM  BGooijen
  Moved some code to TIdScheduler, made ThreadPriority published

  Rev 1.8    3/22/2003 1:49:38 PM  BGooijen
  Fixed warnings (.ShouldStop)

  Rev 1.7    3/13/2003 10:18:30 AM  BGooijen
  Server side fibers, bug fixes

  Rev 1.6    1/23/2003 11:55:24 PM  BGooijen

  Rev 1.5    1/23/2003 8:32:40 PM  BGooijen
  Added termination handler

  Rev 1.3    1/23/2003 11:05:58 AM  BGooijen

  Rev 1.2    1-17-2003 23:22:16  BGooijen
  added MaxThreads property

  Rev 1.1    1/17/2003 03:43:04 PM  JPMugaas
  Updated to use new class.

  Rev 1.0    1/17/2003 03:29:50 PM  JPMugaas
  Renamed from ThreadMgr for new design.

  Rev 1.0    11/13/2002 09:01:32 AM  JPMugaas

  02 Oct 2001 - Allen O'Neill
  Added support for thread priority - new property Threadpriority,
  new line added to OnCreate
}

unit IdSchedulerOfThread;

interface
{$i IdCompilerDefines.inc}

uses
  Classes,
  {$IFDEF HAS_UNIT_Generics_Collections}
  System.Generics.Collections,
  {$ENDIF}
  IdException, IdGlobal, IdScheduler,
  IdThread, IdTask, IdYarn;

type
  {$IFDEF HAS_GENERICS_TThreadList}
  TIdTerminatingThreadList = TThreadList<TIdThreadWithTask>;
  TIdTerminatingList = TList<TIdThreadWithTask>;
  {$ELSE}
  TIdTerminatingThreadList = TThreadList;
  TIdTerminatingList = TList;
  {$ENDIF}

  TIdYarnOfThread = class(TIdYarn)
  protected
    // TODO: should these be [Weak] on ARC systems?
    FScheduler: TIdScheduler;
    FThread: TIdThreadWithTask;
  public
    constructor Create(AScheduler: TIdScheduler; AThread: TIdThreadWithTask); reintroduce;
    destructor Destroy; override;
    //
    property Thread: TIdThreadWithTask read FThread;
  end;

  TIdSchedulerOfThread = class(TIdScheduler)
  protected
    FMaxThreads: Integer;
    FThreadPriority: TIdThreadPriority;
    FThreadClass: TIdThreadWithTaskClass;
    // Tracks worker threads that released their own yarn (IsCurrentThread = True)
    // with FreeOnTerminate = False so they can be deterministically joined
    // (WaitFor + Free) during normal reaping and server shutdown.
    FTerminatingThreads: TIdTerminatingThreadList;
    //
    procedure InitComponent; override;
    procedure ReapTerminatingThreads(AWaitAll: Boolean);
    procedure ReleaseThread(AThread: TIdThreadWithTask);
  public
    destructor Destroy; override;
    function NewThread: TIdThreadWithTask; virtual;
    function NewYarn(AThread: TIdThreadWithTask = nil): TIdYarnOfThread;
    procedure StartYarn(AYarn: TIdYarn; ATask: TIdTask); override;
    procedure TerminateYarn(AYarn: TIdYarn); override;
    procedure TerminateAllYarns; override;
    property ThreadClass: TIdThreadWithTaskClass read FThreadClass write FThreadClass;
  published
    property MaxThreads: Integer read FMaxThreads write FMaxThreads;
    property ThreadPriority: TIdThreadPriority read FThreadPriority write FThreadPriority default tpNormal;
  end;

implementation

uses
  {$IFDEF KYLIXCOMPAT}
  Libc,
  {$ENDIF}
  IdResourceStringsCore, IdThreadSafe, IdExceptionCore, SysUtils;

{ TIdSchedulerOfThread }

destructor TIdSchedulerOfThread.Destroy;
begin
  TerminateAllYarns;
  FreeAndNil(FTerminatingThreads);
  inherited Destroy;
end;

procedure TIdSchedulerOfThread.StartYarn(AYarn: TIdYarn; ATask: TIdTask);
var
  LThread: TIdThreadWithTask;
begin
  LThread := TIdYarnOfThread(AYarn).Thread;
  LThread.Task := ATask;
  LThread.Start;
end;

function TIdSchedulerOfThread.NewThread: TIdThreadWithTask;
begin
  Assert(FThreadClass<>nil);
  if (FMaxThreads <> 0) and (not ActiveYarns.IsCountLessThan(FMaxThreads + 1)) then
    raise EIdSchedulerMaxThreadsExceeded.Create(RSchedMaxThreadEx);

  Result := FThreadClass.Create(nil, IndyFormat('%s User', [Name])); {do not localize}
  if ThreadPriority <> tpNormal then
    IndySetThreadPriority(Result, ThreadPriority);
end;

function TIdSchedulerOfThread.NewYarn(AThread: TIdThreadWithTask): TIdYarnOfThread;
begin
  if not Assigned(AThread) then
    raise EIdException.Create(RSThreadSchedulerThreadRequired); // TODO: create a new Exception class for this

  // Create Yarn
  Result := TIdYarnOfThread.Create(Self, AThread);
end;

procedure TIdSchedulerOfThread.TerminateYarn(AYarn: TIdYarn);
var
  LYarn: TIdYarnOfThread;
  LThread: TIdThreadWithTask;
begin
  Assert(AYarn<>nil);
  LYarn := TIdYarnOfThread(AYarn);
  LThread := LYarn.Thread;
  // A thread that has already FINISHED will never free its Yarn. That happens when
  // the thread is terminated after StartYarn() resumes it but before it reaches
  // the loop in TIdThread.Execute() - the RTL does not even call Execute() when
  // Terminated is already set - so TIdThread.Cleanup() never runs. Treating it as
  // running left the Yarn in ActiveYarns for ever, and TerminateAllYarns() (so
  // TIdCustomTCPServer's shutdown) looped for ever. Free the Yarn here instead,
  // as for a thread that never started; ReleaseYarn() then frees the thread.
  if (LThread <> nil) and (not LThread.Suspended) and (not LThread.Finished) then begin
    // Is still running and will free itself
    LThread.Stop;
    // Dont free the yarn. The thread frees it (IdThread.pas)
  end
  else
  begin
    // If suspended, was created but never started
    // ie waiting on connection accept.
    // If finished, it ended without freeing the Yarn (see above).

    // RLebeau: free the yarn here as well. This allows TIdSchedulerOfThreadPool
    // to put the suspended thread, if present, back in the pool.

    IdDisposeAndNil(LYarn);
  end;
end;

procedure TIdSchedulerOfThread.TerminateAllYarns;
begin
  inherited TerminateAllYarns;
  // Wait for and free all self-terminating worker threads that were moved to
  // FTerminatingThreads instead of using FreeOnTerminate := True, guaranteeing
  // full OS thread exit and RTL cleanup before server shutdown returns.
  ReapTerminatingThreads(True);
end;


procedure TIdSchedulerOfThread.ReapTerminatingThreads(AWaitAll: Boolean);
var
  I: Integer;
  LList: TIdTerminatingList;
  LToFree: TIdTerminatingList;
  LThread: TIdThreadWithTask;
begin
  if FTerminatingThreads = nil then
    Exit;

  // May be called concurrently from multiple threads: listener thread(s) via
  // AcquireYarn(False), worker threads via ReleaseThread(False), and the
  // shutdown thread via TerminateAllYarns(True).
  // Thread safety relies on:
  //   1. LToFree being local to each call,
  //   2. atomically removing each claimed thread from FTerminatingThreads while
  //      holding its lock so no two callers can join/free the same thread, and
  //   3. performing WaitFor and Free strictly outside the lock to prevent
  //      lock-order deadlocks.
  // Note: In TIdCustomTCPServer.Shutdown, StopListening joins all listener
  // threads before TerminateAllYarns runs, so no AcquireYarn caller can still
  // be mid-Free when TerminateAllYarns(True) sees FTerminatingThreads empty.
  LToFree := TIdTerminatingList.Create;
  try
    repeat
      LToFree.Clear;
      LList := FTerminatingThreads.LockList;
      try
        for I := LList.Count - 1 downto 0 do
        begin
          LThread := {$IFDEF HAS_GENERICS_TList}LList.Items[I]{$ELSE}TIdThreadWithTask(LList.Items[I]){$ENDIF};
          // Never call WaitFor on the currently executing thread.
          if (not IsCurrentThread(LThread)) and (AWaitAll or LThread.Finished) then
          begin
            LToFree.Add(LThread);
            LList.Delete(I);
          end;
        end;
      finally
        FTerminatingThreads.UnlockList;
      end;

      for I := 0 to LToFree.Count - 1 do
      begin
        LThread := {$IFDEF HAS_GENERICS_TList}LToFree.Items[I]{$ELSE}TIdThreadWithTask(LToFree.Items[I]){$ENDIF};
        LThread.WaitFor;
        LThread.Free;
      end;
    until (not AWaitAll) or (LToFree.Count = 0);
  finally
    LToFree.Free;
  end;
end;

procedure TIdSchedulerOfThread.ReleaseThread(AThread: TIdThreadWithTask);
begin
  if AThread = nil then
    Exit;

  AThread.Yarn := nil; // Yarn is being destroyed, de-couple it from the thread
  AThread.Terminate;

  // ReleaseYarn() can run in the context of the yarn's own worker thread (when
  // TIdThread.Cleanup() destroys FYarn). A thread cannot WaitFor itself, and
  // setting FreeOnTerminate := True allows the worker thread to outlive
  // TerminateAllYarns() and TIdCustomTCPServer.Destroy(). Instead, keep
  // FreeOnTerminate := False and track the thread in FTerminatingThreads while
  // ActiveYarns is still locked so it can be deterministically joined and freed
  // during normal reaping and shutdown.
  if IsCurrentThread(AThread) then
  begin
    if FTerminatingThreads <> nil then
    begin
      FTerminatingThreads.Add(AThread);
      // Promptly reap previously finished threads so long-running servers do
      // not accumulate unjoined OS threads after connection bursts.
      ReapTerminatingThreads(False);
    end
    else
    begin
      AThread.FreeOnTerminate := True;
    end;
  end
  else
  begin
    {$IFDEF DEPRECATED_TThread_SuspendResume}
    AThread.Suspended := False;
    {$ELSE}
    AThread.Resume;
    {$ENDIF}
    AThread.WaitFor;
    AThread.Free;
  end;
end;

procedure TIdSchedulerOfThread.InitComponent;
begin
  inherited InitComponent;
  FThreadPriority := tpNormal;
  FMaxThreads := 0;
  FThreadClass := TIdThreadWithTask;
  FTerminatingThreads := TIdTerminatingThreadList.Create;
end;

{ TIdYarnOfThread }

constructor TIdYarnOfThread.Create(
  AScheduler: TIdScheduler;
  AThread: TIdThreadWithTask
  );
begin
  inherited Create;
  FScheduler := AScheduler;
  FThread := AThread;
  AThread.Yarn := Self;
end;

destructor TIdYarnOfThread.Destroy;
begin
  FScheduler.ReleaseYarn(Self);
  inherited Destroy;
end;

end.
