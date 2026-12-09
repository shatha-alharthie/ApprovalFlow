using Microsoft.OpenApi.Models;
namespace ApprovalFlow.API.Extensions;
public static class SwaggerExtensions
{
    public static IServiceCollection AddApprovalSwagger(this IServiceCollection services)
    {
        services.AddEndpointsApiExplorer();services.AddSwaggerGen(o=>
        {
            o.SwaggerDoc("v1",new OpenApiInfo{Title="ApprovalFlow API",Version="v1",Description="Sequential approval workflows; database contract V2."});
            o.AddSecurityDefinition("Bearer",new OpenApiSecurityScheme{Type=SecuritySchemeType.Http,Scheme="bearer",BearerFormat="JWT",Description="Paste the access token."});
            o.AddSecurityRequirement(new OpenApiSecurityRequirement{[new OpenApiSecurityScheme{Reference=new OpenApiReference{Type=ReferenceType.SecurityScheme,Id="Bearer"}}]=Array.Empty<string>()});
        });return services;
    }
}
