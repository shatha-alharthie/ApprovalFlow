using Microsoft.Data.SqlClient;
using System.Text.Json;
namespace ApprovalFlow.DAL.Models;
internal static class ResultMapper
{
    private static string Text(SqlDataReader r,string n)=>r.GetString(r.GetOrdinal(n));
    private static string? NullableText(SqlDataReader r,string n)=>r.IsDBNull(r.GetOrdinal(n))?null:Text(r,n);
    private static int Int(SqlDataReader r,string n)=>r.GetInt32(r.GetOrdinal(n));
    private static int? NullableInt(SqlDataReader r,string n)=>r.IsDBNull(r.GetOrdinal(n))?null:Int(r,n);
    private static bool Bool(SqlDataReader r,string n)=>r.GetBoolean(r.GetOrdinal(n));
    private static DateTime Utc(SqlDataReader r,string n)=>DateTime.SpecifyKind(r.GetDateTime(r.GetOrdinal(n)),DateTimeKind.Utc);
    private static DateTime? NullableUtc(SqlDataReader r,string n)=>r.IsDBNull(r.GetOrdinal(n))?null:Utc(r,n);
    private static JsonElement Parse(string value){using var doc=JsonDocument.Parse(value);return doc.RootElement.Clone();}
    private static JsonElement? NullableJson(SqlDataReader r,string n)=>NullableText(r,n) is string value?Parse(value):null;
    public static MutationResult MutationResult(SqlDataReader r)=>new(Parse(Text(r,"ResultJson")),Bool(r,"Replayed"));
    public static UserInfo UserInfo(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"FullName"),Text(r,"Username"),Bool(r,"IsActive"),Text(r,"Role"));
    public static LoginUser LoginUser(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"FullName"),Text(r,"Username"),Bool(r,"IsActive"),Text(r,"Role"),Text(r,"PasswordHash"));
    public static RotationResult RotationResult(SqlDataReader r)=>new(Text(r,"Outcome"),NullableText(r,"PublicID"),NullableText(r,"Role"));
    public static RequestTypeInfo RequestTypeInfo(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"Code"),Text(r,"Name"),Bool(r,"IsActive"));
    public static WorkflowVersion WorkflowVersion(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"Name"),Int(r,"Version"),Bool(r,"IsActive"),Utc(r,"CreatedAt"),NullableUtc(r,"PublishedAt"));
    public static WorkflowInfo WorkflowInfo(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"RequestTypePublicID"),Text(r,"Name"),Int(r,"Version"),Bool(r,"IsActive"),Utc(r,"CreatedAt"),NullableUtc(r,"PublishedAt"));
    public static WorkflowStep WorkflowStep(SqlDataReader r)=>new(Int(r,"StepOrder"),Text(r,"Name"),Text(r,"ApproverPublicID"));
    public static RequestInfo RequestInfo(SqlDataReader r)=>new(Text(r,"PublicID"),Text(r,"RequestTypePublicID"),Text(r,"RequestTypeName"),NullableText(r,"WorkflowPublicID"),NullableInt(r,"WorkflowVersion"),Text(r,"RequesterPublicID"),Text(r,"Title"),Text(r,"Description"),Text(r,"Status"),NullableInt(r,"CurrentStepOrder"),Utc(r,"CreatedAt"),NullableUtc(r,"SubmittedAt"),NullableUtc(r,"CompletedAt"));
    public static RequestStep RequestStep(SqlDataReader r)=>new(Int(r,"StepOrder"),Text(r,"Name"),Text(r,"ApproverPublicID"),Text(r,"Status"));
    public static DecisionInfo DecisionInfo(SqlDataReader r)=>new(Int(r,"StepOrder"),Text(r,"Name"),Text(r,"ActorPublicID"),Text(r,"Decision"),NullableText(r,"Comment"),Utc(r,"CreatedAt"));
    public static AuditEntry AuditEntry(SqlDataReader r)=>new(NullableText(r,"ActorPublicID"),Text(r,"EntityType"),Text(r,"Action"),NullableJson(r,"OldValues"),NullableJson(r,"NewValues"),Utc(r,"CreatedAt"),NullableText(r,"EntityPublicID"));
}
