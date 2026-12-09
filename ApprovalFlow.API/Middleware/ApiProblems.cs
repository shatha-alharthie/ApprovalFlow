using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
namespace ApprovalFlow.API.Middleware;
public static class ApiProblems
{
    public static string Trace(HttpContext context)=>Activity.Current?.Id??context.TraceIdentifier;
    public static Task WriteAsync(HttpContext context,int status,string title)
    {
        context.Response.StatusCode=status;
        var problem=new ProblemDetails{Status=status,Title=title,Instance=context.Request.Path};
        problem.Extensions["traceId"]=Trace(context);
        return context.Response.WriteAsJsonAsync(problem,options:null,contentType:"application/problem+json",cancellationToken:context.RequestAborted);
    }
}
