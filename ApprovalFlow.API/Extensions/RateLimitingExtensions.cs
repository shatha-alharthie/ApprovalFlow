using Microsoft.AspNetCore.RateLimiting;
using System.Threading.RateLimiting;
using ApprovalFlow.API.Middleware;
namespace ApprovalFlow.API.Extensions;
public static class RateLimitingExtensions
{
    public static IServiceCollection AddApprovalRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(options=>
        {
            options.RejectionStatusCode=429;
            options.AddPolicy("auth",context=>RateLimitPartition.GetFixedWindowLimiter(context.Connection.RemoteIpAddress?.ToString()??"unknown",_=>new FixedWindowRateLimiterOptions{PermitLimit=10,Window=TimeSpan.FromMinutes(1),QueueLimit=0,AutoReplenishment=true}));
            options.OnRejected=async (context,ct)=>
            {
                if(context.Lease.TryGetMetadata(MetadataName.RetryAfter,out var delay))context.HttpContext.Response.Headers.RetryAfter=Math.Ceiling(delay.TotalSeconds).ToString(System.Globalization.CultureInfo.InvariantCulture);
                await ApiProblems.WriteAsync(context.HttpContext,429,"Too many authentication requests.");
            };
        });return services;
    }
}
