using ApprovalFlow.BLL;
using Microsoft.Data.SqlClient;
namespace ApprovalFlow.API.Middleware;
public sealed class GlobalExceptionMiddleware(RequestDelegate next,ILogger<GlobalExceptionMiddleware> logger)
{
    public async Task InvokeAsync(HttpContext context)
    {
        try{await next(context);}
        catch(OperationCanceledException) when(context.RequestAborted.IsCancellationRequested){/* Client disconnected. No retry. */}
        catch(Exception ex) when(!context.Response.HasStarted)
        {
            var (status,title)=Map(ex);
            // Do not log exception messages, parameters, SQL text, bodies or secrets.
            if(status>=500)logger.LogError("Request failed: {ErrorType}, SQL number {SqlNumber}, trace {TraceId}",ex.GetType().Name,(ex as SqlException)?.Number,ApiProblems.Trace(context));
            context.Response.Clear();
            if(status==401)context.Response.Headers.WWWAuthenticate="Bearer";
            await ApiProblems.WriteAsync(context,status,title);
        }
    }
    private static (int,string) Map(Exception error)=>error switch
    {
        InputException e=>(400,e.Message),
        AuthenticationException=>(401,"Invalid credentials or session."),
        SqlException e=>e.Number switch
        {
            51001=>(401,"Authentication required or inactive account."),
            51002=>(403,"Access forbidden."),
            51003=>(400,"Invalid input."),
            51004=>(409,"Idempotency key conflicts with the original payload."),
            51005=>(404,"Resource not found."),
            51006=>(409,"Operation conflicts with the current business state."),
            51009=>(409,"History is immutable."),
            51010 when e.Message.Contains("Could not acquire write lock",StringComparison.Ordinal)=>(503,"Database temporarily unavailable; retry only when safe."),
            51010=>(500,"Database operation contract failed."),
            2601 or 2627 or 547=>(409,"Operation conflicts with a database constraint."),
            1205 or 1222 or -2=>(503,"Database temporarily unavailable; retry only when safe."),
            _=>(500,"An unexpected error occurred.")
        },
        _=>(500,"An unexpected error occurred.")
    };
}
