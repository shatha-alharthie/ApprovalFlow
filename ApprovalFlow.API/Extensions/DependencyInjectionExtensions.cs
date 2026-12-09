using ApprovalFlow.DAL;
using ApprovalFlow.DAL.Repositories;
using ApprovalFlow.BLL.Services;
namespace ApprovalFlow.API.Extensions;
public static class DependencyInjectionExtensions
{
    public static IServiceCollection AddApprovalServices(this IServiceCollection services,IConfiguration config)
    {
        var cs=config.GetConnectionString("ApprovalFlow");
        if(string.IsNullOrWhiteSpace(cs))throw new InvalidOperationException("ConnectionStrings:ApprovalFlow is required.");
        services.AddSingleton(new SqlExecutor(cs));
        services.AddScoped<IUsersRepository,UsersRepository>();
        services.AddScoped<UsersService>();
        services.AddScoped<IAuthRepository,AuthRepository>();
        services.AddScoped<AuthService>();
        services.AddScoped<IRequestTypesRepository,RequestTypesRepository>();
        services.AddScoped<RequestTypesService>();
        services.AddScoped<IWorkflowsRepository,WorkflowsRepository>();
        services.AddScoped<WorkflowsService>();
        services.AddScoped<IWorkflowStepsRepository,WorkflowStepsRepository>();
        services.AddScoped<WorkflowStepsService>();
        services.AddScoped<IRequestsRepository,RequestsRepository>();
        services.AddScoped<RequestsService>();
        services.AddScoped<IApprovalDecisionsRepository,ApprovalDecisionsRepository>();
        services.AddScoped<ApprovalDecisionsService>();
        services.AddScoped<IAuditLogsRepository,AuditLogsRepository>();
        services.AddScoped<AuditLogsService>();
        return services;
    }
}
