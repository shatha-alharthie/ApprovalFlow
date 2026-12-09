using System.ComponentModel.DataAnnotations;
namespace ApprovalFlow.API.Contracts;
public sealed class UsersCreateBody
{
    [Required,StringLength(150)] public string FullName {get;init;} = null!;
    [Required,StringLength(100)] public string Username {get;init;} = null!;
    [Required,StringLength(72,MinimumLength=12)] public string Password {get;init;} = null!;
    [Required,StringLength(30)] public string Role {get;init;} = null!;
}
public sealed class UsersUpdateBody
{
    [Required,StringLength(150)] public string FullName {get;init;} = null!;
    [Required,StringLength(100)] public string Username {get;init;} = null!;
}
public sealed class UsersSetActiveBody
{
    [Required] public bool? IsActive {get;init;}
}
public sealed class UsersChangeRoleBody
{
    [Required,StringLength(30)] public string Role {get;init;} = null!;
}
public sealed class RequestTypesCreateBody
{
    [Required,StringLength(30)] public string Code {get;init;} = null!;
    [Required,StringLength(150)] public string Name {get;init;} = null!;
}
public sealed class RequestTypesUpdateBody
{
    [Required,StringLength(150)] public string Name {get;init;} = null!;
}
public sealed class RequestTypesSetActiveBody
{
    [Required] public bool? IsActive {get;init;}
}
public sealed class WorkflowsCreateVersionBody
{
    [Required,StringLength(150)] public string Name {get;init;} = null!;
}
public sealed class WorkflowStepsAddBody
{
    [Range(1,int.MaxValue)] public int StepOrder {get;init;}
    [Required,StringLength(150)] public string Name {get;init;} = null!;
    [Required,RegularExpression("^[1-9][0-9]{8}$")] public string ApproverPublicID {get;init;} = null!;
}
public sealed class WorkflowStepsUpdateBody
{
    [Required,StringLength(150)] public string Name {get;init;} = null!;
    [Required,RegularExpression("^[1-9][0-9]{8}$")] public string ApproverPublicID {get;init;} = null!;
}
public sealed class RequestsCreateBody
{
    [Required,RegularExpression("^[1-9][0-9]{5}$")] public string TypePublicID {get;init;} = null!;
    [Required,StringLength(200)] public string Title {get;init;} = null!;
    [Required(AllowEmptyStrings=true),StringLength(2000)] public string Description {get;init;} = string.Empty;
}
public sealed class RequestsUpdateDraftBody
{
    [Required,StringLength(200)] public string Title {get;init;} = null!;
    [Required(AllowEmptyStrings=true),StringLength(2000)] public string Description {get;init;} = string.Empty;
}
public sealed class ApprovalDecisionsApproveBody
{
    [Range(1,int.MaxValue)] public int ExpectedStepOrder {get;init;}
    [StringLength(1000)] public string? Comment {get;init;}
}
public sealed class ApprovalDecisionsRejectBody
{
    [Range(1,int.MaxValue)] public int ExpectedStepOrder {get;init;}
    [Required,StringLength(1000)] public string Comment {get;init;} = null!;
}
public sealed class LoginBody
{
    [Required,StringLength(100)] public string Username {get;init;}=null!;
    [Required,StringLength(72,MinimumLength=12)] public string Password {get;init;}=null!;
}
public sealed class RefreshBody { [Required,StringLength(44,MinimumLength=44)] public string RefreshToken {get;init;}=null!; }
