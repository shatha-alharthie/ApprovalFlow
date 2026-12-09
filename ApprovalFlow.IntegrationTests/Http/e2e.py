#!/usr/bin/env python3
"""Local development only. Uses uniquely named test records; does not delete existing data."""
import base64, getpass, json, ssl, sys, time, uuid, urllib.request, urllib.error, urllib.parse
from collections import deque

BASE = 'https://localhost:7149'
checks = 0
calls = deque()
# Trust bypass is intentionally limited to literal loopback HTTPS in this test runner.
ctx = ssl._create_unverified_context()
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
opener = urllib.request.build_opener(NoRedirect(), urllib.request.HTTPSHandler(context=ctx), urllib.request.ProxyHandler({}))
def key(): return str(uuid.uuid4())
def require(ok, label):
    global checks
    if not ok: raise AssertionError(label)
    checks += 1
    print(f'PASS {checks:03d} {label}', flush=True)
def field(d, name):
    return next(v for k,v in d.items() if k.lower()==name.lower())
def api(method,path,expected,token=None,body=None,k=None,label=None):
    # The API uses a fixed 10/min auth limiter. Pace rather than automatically retry refresh.
    if path in ('/api/auth/login','/api/auth/refresh'):
        now=time.monotonic()
        while calls and now-calls[0]>=65: calls.popleft()
        if len(calls)>=8:
            delay=max(0,65-(now-calls[0])); print(f'Auth rate-limit pacing: {delay:.0f}s',flush=True); time.sleep(delay)
            while calls and time.monotonic()-calls[0]>=65: calls.popleft()
        calls.append(time.monotonic())
    headers={'Accept':'application/json'}
    if token: headers['Authorization']='Bearer '+token
    if k is not None: headers['Idempotency-Key']=k
    payload=None if body is None else json.dumps(body).encode()
    if payload is not None: headers['Content-Type']='application/json'
    req=urllib.request.Request(BASE+path,data=payload,headers=headers,method=method)
    try:
        with opener.open(req,timeout=40) as res: status=res.status; raw=res.read()
    except urllib.error.HTTPError as e: status=e.code; raw=e.read()
    # Never dump credentials, tokens or arbitrary response bodies.
    require(status in ((expected,) if isinstance(expected,int) else expected), f'{label or method+" "+path}: HTTP {status}, expected {expected}')
    return json.loads(raw) if raw else None
def result(d):
    r=field(d,'result'); assert isinstance(r,dict),'Mutation result must be a JSON object'; return r
def pid(d): return field(result(d),'PublicID')
def state(d,s,order):
    r=result(d);require(field(r,'Status')==s and field(r,'CurrentStepOrder')==order,f'state {s}, step {order}')
def login(u,p,expected=200): return api('POST','/api/auth/login',expected,body={'username':u,'password':p},label='Login')
def access(d):return field(d,'accessToken')
def refresh(d,expected=200):return api('POST','/api/auth/refresh',expected,body={'refreshToken':field(d,'refreshToken')},label='Refresh')
def run():
    global BASE
    BASE=input('Local HTTPS API URL [https://localhost:7149]: ').strip().rstrip('/') or BASE
    u=urllib.parse.urlparse(BASE)
    if u.scheme!='https' or u.hostname not in ('localhost','127.0.0.1','::1') or u.username or u.password or u.path or u.query or u.fragment:raise ValueError('Loopback HTTPS origin only.')
    if input('Dedicated local development API/DB? Test records remain. Type YES: ')!='YES':raise ValueError('Cancelled.')
    adminpw=getpass.getpass('Local admin password: ');tag=uuid.uuid4().hex[:12];pw='Test!'+uuid.uuid4().hex
    api('GET','/health',200);api('GET','/api/auth/me',401)
    admin=login('admin',adminpw);ad=access(admin);me=api('GET','/api/auth/me',200,ad);require(field(me,'role')=='Admin' and len(field(me,'publicID'))==9,'Admin identity')
    api('POST','/api/auth/login',401,body={'username':'missing_'+tag,'password':pw},label='Unknown username rejected')
    def user(role,suffix):
        name='AF_'+tag+'_'+suffix;d=api('POST','/api/users',201,ad,{'fullName':name,'username':name,'password':pw,'role':role});i=pid(d);require(len(i)==9 and i.isascii() and i.isdigit(),'9-digit user ID');return name,i
    rn,ri=user('Requester','r');an,ai=user('Approver','a');bn,bi=user('Approver','b');dn,di=user('Auditor','d');xn,xi=user('Requester','x')
    api('GET','/api/users',200,ad);api('GET','/api/users/'+ri,200,ad);api('PUT','/api/users/'+ri,200,ad,{'fullName':'Updated '+tag,'username':rn})
    r=access(login(rn,pw));a=access(login(an,pw));b=access(login(bn,pw));d=access(login(dn,pw));xs=login(xn,pw);x=access(xs)
    api('GET','/api/users',403,r);api('GET','/api/users/'+ai,403,r);api('GET','/api/users/'+ri,200,r)
    code='AF_'+tag;k=key();body={'code':code,'name':'Test type'}
    api('POST','/api/request-types',403,r,body,key());api('POST','/api/request-types',400,ad,body);api('POST','/api/request-types',400,ad,body,'bad')
    t=pid(api('POST','/api/request-types',201,ad,body,k));require(len(t)==6 and t.isdigit(),'6-digit request type')
    rep=api('POST','/api/request-types',200,ad,body,k);require(field(rep,'replayed') is True and pid(rep)==t,'Type replay same ID');api('POST','/api/request-types',409,ad,{**body,'name':'Changed'},k)
    tp='/api/request-types/'+t;api('PUT',tp,200,ad,{'name':'Updated type'},key());api('PATCH',tp+'/active',200,ad,{'isActive':False},key());api('PATCH',tp+'/active',200,ad,{'isActive':True},key());api('GET','/api/request-types',200,r);api('GET','/api/request-types?pageSize=101',400,r)
    def workflow(name):return pid(api('POST',tp+'/workflows',201,ad,{'name':name},key()))
    def add(w,n,i,name):return api('POST','/api/workflows/'+w+'/steps',201,ad,{'stepOrder':n,'name':name,'approverPublicID':i},key())
    def publish(w):return api('POST','/api/workflows/'+w+'/publish',200,ad,k=key())
    w=workflow('Version 1');wp='/api/workflows/'+w;api('POST',wp+'/publish',409,ad,k=key());add(w,1,ai,'First');add(w,2,bi,'Second');api('PUT',wp+'/steps/2',200,ad,{'name':'Second updated','approverPublicID':bi},key());add(w,3,ai,'Temporary');api('DELETE',wp+'/steps/3',200,ad,k=key());publish(w)
    wf=api('GET',wp,200,ad);require(len(field(wf,'steps'))==2,'Workflow two result sets');api('GET',tp+'/workflows',200,ad);api('GET',wp,403,r);api('PUT',wp+'/steps/1',409,ad,{'name':'No change','approverPublicID':ai},key())
    def request(title):return pid(api('POST','/api/requests',201,r,{'typePublicID':t,'title':title,'description':'Test'},key()))
    def submit(q,k=None):return api('POST','/api/requests/'+q+'/submit',200,r,k=k or key())
    def decision(q,token,order,action='approve',comment=None,expected=200,k=None):return api('POST','/api/requests/'+q+'/'+action,expected,token,{'expectedStepOrder':order,'comment':comment},k or key())
    q=request('Two stages '+tag);qp='/api/requests/'+q;api('PUT',qp,200,r,{'title':'Edited '+tag,'description':'Updated'},key());k=key();state(submit(q,k),'Pending',1);require(field(submit(q,k),'replayed') is True,'Submit replay');api('PUT',qp,409,r,{'title':'No','description':''},key())
    api('GET',qp,404,x);api('GET',qp,404,ad);api('GET',qp,404,b);api('GET',qp,200,a);api('GET',qp,200,d);api('GET','/api/requests/mine',200,r);api('GET','/api/requests/assigned',200,a);api('GET','/api/requests/audit',200,d);api('GET','/api/requests/audit',403,ad)
    decision(q,b,2,expected=409);decision(q,r,1,expected=403);decision(q,a,1,'reject','',400)
    w2=workflow('Version 2');add(w2,1,bi,'New version step');publish(w2)
    k=key();state(decision(q,a,1,k=k),'Pending',2);require(field(decision(q,a,1,k=k),'replayed') is True,'Decision replay');decision(q,a,1,comment='changed',expected=409,k=k);api('POST',qp+'/cancel',409,r,k=key());state(decision(q,b,2),'Approved',None);decision(q,b,2,expected=409)
    detail=api('GET',qp,200,r);require(field(field(detail,'request'),'workflowPublicID')==w and len(field(detail,'steps'))==2 and len(field(detail,'decisions'))==2,'Three result sets and old workflow snapshot');require(len(api('GET',qp+'/decisions',200,d))==2,'Two decisions');api('GET',qp+'/decisions',404,x)
    q2=request('Reject '+tag);state(submit(q2),'Pending',1);state(decision(q2,b,1,'reject','Reason'),'Rejected',None);require(field(field(api('GET','/api/requests/'+q2,200,r),'request'),'workflowPublicID')==w2,'New request uses v2')
    q3=request('Cancel pending '+tag);submit(q3);state(api('POST','/api/requests/'+q3+'/cancel',200,r,k=key()),'Cancelled',None)
    q4=request('Cancel draft '+tag);state(api('POST','/api/requests/'+q4+'/cancel',200,r,k=key()),'Cancelled',None)
    w3=workflow('Draft audit');add(w3,1,ai,'Deleted step');api('DELETE','/api/workflows/'+w3+'/steps/1',200,ad,k=key());logs=api('GET','/api/audit-logs?pageSize=100',200,d);require(any(field(e,'action')=='WorkflowSteps_Remove' and field(e,'entityPublicID')==w3 and field(field(e,'oldValues'),'WorkflowPublicID')==w3 for e in logs),'Deleted step audit retains workflow ID');api('GET','/api/audit-logs',403,r)
    api('POST','/api/workflows/'+w2+'/deactivate',200,ad,k=key());q5=request('No active workflow '+tag);api('POST','/api/requests/'+q5+'/submit',409,r,k=key());api('POST','/api/requests/'+q5+'/cancel',200,r,k=key())
    # Separate disposable user: refresh/replay/logout and stale-role checks, never admin logout-all.
    rot=refresh(xs);require(field(rot,'refreshToken')!=field(xs,'refreshToken'),'Refresh token rotated');refresh(xs,401);refresh(rot,401)
    xs=login(xn,pw);x=access(xs);api('POST','/api/auth/logout',204,x,{'refreshToken':field(xs,'refreshToken')});refresh(xs,401)
    xs=login(xn,pw);x=access(xs);api('POST','/api/auth/logout-all',204,x);refresh(xs,401)
    xs=login(xn,pw);x=access(xs);api('PATCH','/api/users/'+xi+'/role',200,ad,{'role':'Auditor'});api('GET','/api/requests/mine',403,x);refresh(xs,401)
    xs=login(xn,pw);x=access(xs);require(field(xs,'role')=='Auditor','New JWT role');api('PATCH','/api/users/'+xi+'/active',200,ad,{'isActive':False});api('GET','/api/auth/me',401,x);login(xn,pw,401);refresh(xs,401);api('PATCH','/api/users/'+xi+'/active',200,ad,{'isActive':True});api('GET','/api/users/'+xi,200,ad)
    # Wrong role / malformed JWT and invalid id are rejected.
    api('GET','/api/auth/me',401,'invalid');api('GET','/api/requests/abc',400,r)
    print(f'\nALL {checks} HTTP checks passed. Tag={tag}. Test records remain in development DB.',flush=True)
if __name__=='__main__':
    try:run()
    except Exception as e:
        print(f'FAIL after {checks} checks: {type(e).__name__}: {e}',file=sys.stderr);sys.exit(1)
