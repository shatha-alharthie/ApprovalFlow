using ApprovalFlow.API.Extensions;
using ApprovalFlow.API.Middleware;
using ApprovalFlow.API.Security;
using Microsoft.AspNetCore.Mvc;
if (args.Length == 1 && args[0] == "--hash-password") { Environment.ExitCode = PasswordHashCommand.Run(); return; }
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddControllers().ConfigureApiBehaviorOptions(options =>
{
    options.InvalidModelStateResponseFactory = context =>
    {
        // Avoid echoing malformed input values (including secrets) in binding errors.
        var problem = new ValidationProblemDetails(context.ModelState.Where(x => x.Value?.Errors.Count > 0).ToDictionary(x => x.Key, _ => new[] { "Invalid or missing value." })) { Status = 400, Title = "Validation failed." };
        problem.Extensions["traceId"] = ApiProblems.Trace(context.HttpContext);
        return new BadRequestObjectResult(problem) { ContentTypes = { "application/problem+json" } };
    };
});
builder.Services.AddApprovalServices(builder.Configuration);
builder.Services.AddApprovalAuthentication(builder.Configuration);
builder.Services.AddApprovalSwagger();
builder.Services.AddApprovalRateLimiting();
var app = builder.Build();
app.UseMiddleware<GlobalExceptionMiddleware>();
if (!app.Environment.IsDevelopment()) app.UseHsts();
app.UseHttpsRedirection();
if (app.Environment.IsDevelopment()) { app.UseSwagger(); app.UseSwaggerUI(); }
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.MapGet("/health", () => Results.Ok(new { status = "Healthy" })).AllowAnonymous();
app.Run();
