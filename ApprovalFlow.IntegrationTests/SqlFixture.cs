using System.Text.RegularExpressions;
using ApprovalFlow.DAL;
using Microsoft.Data.SqlClient;
using Xunit;
namespace ApprovalFlow.IntegrationTests;
public sealed class SqlFixture : IAsyncLifetime
{
    public string DatabaseName {get;} = "ApprovalFlowTest_"+Guid.NewGuid().ToString("N");
    private string? master;
    private bool created;
    public string ConnectionString {get;private set;} = null!;
    public SqlExecutor Db => new(ConnectionString);
    public async Task InitializeAsync()
    {
        var raw=Environment.GetEnvironmentVariable("APPROVALFLOW_TEST_SQL") ?? throw new InvalidOperationException("Set APPROVALFLOW_TEST_SQL to a local test SQL Server connection string.");
        var path=Environment.GetEnvironmentVariable("APPROVALFLOW_TEST_SCHEMA") ?? throw new InvalidOperationException("Set APPROVALFLOW_TEST_SCHEMA to the trusted fresh V2 SQL file.");
        var bytes=await File.ReadAllBytesAsync(path);
        if(!Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(bytes)).Equals("572BB44A1D88F4858F7F8774E55A0435E5AE479CA2718CA7CEE3B953839BE638",StringComparison.Ordinal))throw new InvalidOperationException("Schema hash mismatch; use the unmodified V2 test asset.");
        var sql=await File.ReadAllTextAsync(path);
        if(!sql.Contains("ApprovalFlowDB | v2") || !sql.Contains("CREATE DATABASE ApprovalFlowDB;") || !sql.Contains("USE ApprovalFlowDB;"))throw new InvalidOperationException("Expected the original trusted V2 fresh-install SQL script.");
        var cs=new SqlConnectionStringBuilder(raw){InitialCatalog="master",Pooling=false};
        var host=cs.DataSource.Split('\\')[0].Split(',')[0];
        if(host.StartsWith("tcp:",StringComparison.OrdinalIgnoreCase))host=host[4..];
        if(!new[]{".","(local)","localhost","127.0.0.1",Environment.MachineName}.Contains(host,StringComparer.OrdinalIgnoreCase))throw new InvalidOperationException("Integration tests must use a local SQL Server instance.");
        master=cs.ConnectionString;
        cs.InitialCatalog=DatabaseName;ConnectionString=cs.ConnectionString;
        await using var c=new SqlConnection(master);await c.OpenAsync();
        try{
            await Run(c,$"CREATE DATABASE [{DatabaseName}]");created=true;
            // Run only schema batches AFTER the original CREATE DATABASE / USE header.
            var marker="USE ApprovalFlowDB;";var start=sql.IndexOf(marker,StringComparison.Ordinal)+marker.Length;
            var schema=sql[start..];c.ChangeDatabase(DatabaseName);
            foreach(var batch in Regex.Split(schema,@"^\s*GO\s*(?:--[^\r\n]*)?$",RegexOptions.Multiline|RegexOptions.IgnoreCase))
                if(!string.IsNullOrWhiteSpace(batch))await Run(c,batch);
            await using var cmd=c.CreateCommand();cmd.CommandText="dbo.SP_BootstrapAdmin";cmd.CommandType=System.Data.CommandType.StoredProcedure;
            cmd.Parameters.Add(new SqlParameter("@FullName",System.Data.SqlDbType.NVarChar,150){Value="Integration Admin"});
            cmd.Parameters.Add(new SqlParameter("@Username",System.Data.SqlDbType.NVarChar,100){Value="integration_admin"});
            cmd.Parameters.Add(new SqlParameter("@PasswordHash",System.Data.SqlDbType.VarChar,255){Value=BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N"),12)});
            await cmd.ExecuteNonQueryAsync();
        }catch{await c.CloseAsync();await DisposeAsync();throw;}
    }
    public static async Task Run(SqlConnection c,string sql){await using var cmd=c.CreateCommand();cmd.CommandText=sql;cmd.CommandTimeout=90;await cmd.ExecuteNonQueryAsync();}
    public async Task Exec(string sql){await using var c=new SqlConnection(ConnectionString);await c.OpenAsync();await Run(c,sql);}
    public async Task<T> Scalar<T>(string sql){await using var c=new SqlConnection(ConnectionString);await c.OpenAsync();await using var cmd=c.CreateCommand();cmd.CommandText=sql;return (T)(await cmd.ExecuteScalarAsync())!;}
    public async Task DisposeAsync(){if(!created||master is null)return; if(!Regex.IsMatch(DatabaseName,@"\AApprovalFlowTest_[0-9a-f]{32}\z"))throw new InvalidOperationException("Unsafe cleanup name.");await using var c=new SqlConnection(master);await c.OpenAsync();await Run(c,$"IF DB_ID(N'{DatabaseName}') IS NOT NULL BEGIN ALTER DATABASE [{DatabaseName}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [{DatabaseName}]; END");created=false;}
}
