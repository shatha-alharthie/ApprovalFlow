using System.Security.Claims;
using ApprovalFlow.API.Security;
using ApprovalFlow.BLL.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using ApprovalFlow.API.Middleware;
namespace ApprovalFlow.API.Extensions;
public static class AuthenticationExtensions
{
    public static IServiceCollection AddApprovalAuthentication(this IServiceCollection services,IConfiguration configuration)
    {
        var settings=configuration.GetSection("Jwt").Get<JwtSettings>()??throw new InvalidOperationException("Missing JWT configuration.");
        var key=settings.GetKey();services.AddSingleton(settings);services.AddSingleton<IAccessTokenIssuer,JwtTokenIssuer>();
        services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(o=>
        {
            o.MapInboundClaims=false;o.IncludeErrorDetails=false;o.SaveToken=false;
            o.TokenValidationParameters=new TokenValidationParameters
            {
                ValidateIssuer=true,ValidIssuer=settings.Issuer,ValidateAudience=true,ValidAudience=settings.Audience,
                ValidateLifetime=true,RequireExpirationTime=true,ValidateIssuerSigningKey=true,RequireSignedTokens=true,
                IssuerSigningKey=new SymmetricSecurityKey(key),ValidAlgorithms=new[]{SecurityAlgorithms.HmacSha256},
                ClockSkew=TimeSpan.Zero,NameClaimType="sub",RoleClaimType="role"
            };
            o.Events=new JwtBearerEvents
            {
                OnTokenValidated=context=>
                {
                    var subject=context.Principal?.FindFirstValue("sub");var role=context.Principal?.FindFirstValue("role");
                    if(subject is null||subject.Length!=9||subject[0]=='0'||subject.Any(c=>c<'0'||c>'9')||role is not ("Admin" or "Requester" or "Approver" or "Auditor"))context.Fail("Invalid identity.");
                    return Task.CompletedTask;
                },
                OnChallenge=async context=>
                {
                    context.HandleResponse();context.Response.Headers.WWWAuthenticate="Bearer";
                    await ApiProblems.WriteAsync(context.HttpContext,401,"Authentication required.");
                },
                OnForbidden=context=>ApiProblems.WriteAsync(context.HttpContext,403,"Access forbidden.")
            };
        });
        services.AddAuthorization();return services;
    }
}
