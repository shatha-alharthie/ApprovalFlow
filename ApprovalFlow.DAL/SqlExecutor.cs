using System.Data;
using Microsoft.Data.SqlClient;
namespace ApprovalFlow.DAL;
public sealed class SqlExecutor(string connectionString)
{
    public static SqlParameter Param(string name, SqlDbType type, int size, object? value)
    {
        var p=new SqlParameter(name,type){Value=value??DBNull.Value};
        if(size>0) p.Size=size;
        if(type==SqlDbType.DateTime2) p.Scale=3;
        return p;
    }
    private SqlCommand Command(SqlConnection c,string name,SqlParameter[] parameters)
    {
        var command=c.CreateCommand(); command.CommandType=CommandType.StoredProcedure;
        command.CommandText=name; command.CommandTimeout=30; command.Parameters.AddRange(parameters); return command;
    }
    public async Task<T> QueryAsync<T>(string name,SqlParameter[] parameters,Func<SqlDataReader,CancellationToken,Task<T>> map,CancellationToken ct)
    {
        await using var connection=new SqlConnection(connectionString); await connection.OpenAsync(ct);
        await using var command=Command(connection,name,parameters);
        await using var reader=await command.ExecuteReaderAsync(ct);
        var result=await map(reader,ct);
        // Drain remaining results so errors after SELECT (including commit failures) surface.
        while(await reader.NextResultAsync(ct)) while(await reader.ReadAsync(ct)) { }
        return result;
    }
    public async Task ExecuteAsync(string name,SqlParameter[] parameters,CancellationToken ct)
    {
        await using var connection=new SqlConnection(connectionString); await connection.OpenAsync(ct);
        await using var command=Command(connection,name,parameters); await command.ExecuteNonQueryAsync(ct);
    }
    public static async Task<IReadOnlyList<T>> Rows<T>(SqlDataReader r,Func<SqlDataReader,T> map,CancellationToken ct)
    {var rows=new List<T>();while(await r.ReadAsync(ct))rows.Add(map(r));return rows;}
    public static async Task<T?> Optional<T>(SqlDataReader r,Func<SqlDataReader,T> map,CancellationToken ct) where T:class
    {if(!await r.ReadAsync(ct))return null;var row=map(r);if(await r.ReadAsync(ct))throw new InvalidDataException("Unexpected extra row.");return row;}
    public static async Task<T> Required<T>(SqlDataReader r,Func<SqlDataReader,T> map,CancellationToken ct) where T:class
    =>await Optional(r,map,ct)??throw new InvalidDataException("Expected a SQL result row.");
    public static async Task Next(SqlDataReader r,CancellationToken ct)
    {if(!await r.NextResultAsync(ct))throw new InvalidDataException("Expected another SQL result set.");}
}
