using ApprovalFlow.BLL;
using ApprovalFlow.BLL.Services;
using ApprovalFlow.DAL;
using System.Data;
using Xunit;
namespace ApprovalFlow.UnitTests;
public class ValidationTests
{
    [Theory]
    [InlineData("100000",6)] [InlineData("100000000",9)] [InlineData("999999999",9)]
    public void ValidIds(string id,int n)=>Validation.Id(id,n,"id");
    [Theory]
    [InlineData(null,9)] [InlineData("100000",9)] [InlineData("000000001",9)] [InlineData("١٠٠٠٠٠",6)] [InlineData("10000a",6)] [InlineData("100000 ",6)]
    public void InvalidIds(string? id,int n)=>Assert.Throws<InputException>(()=>Validation.Id(id,n,"id"));
    [Theory] [InlineData("Admin")] [InlineData("Requester")] [InlineData("Approver")] [InlineData("Auditor")]
    public void ValidRoles(string role)=>Validation.Role(role);
    [Theory] [InlineData("admin")] [InlineData("Manager")] [InlineData(null)]
    public void InvalidRoles(string? role)=>Assert.Throws<InputException>(()=>Validation.Role(role));
    [Theory] [InlineData(0,1)] [InlineData(0,100)] [InlineData(10,50)]
    public void ValidPagination(int offset,int size)=>Validation.Pagination(offset,size);
    [Theory] [InlineData(-1,50)] [InlineData(0,0)] [InlineData(0,101)]
    public void InvalidPagination(int offset,int size)=>Assert.Throws<InputException>(()=>Validation.Pagination(offset,size));
    [Fact] public void EmptyKeyRejected()=>Assert.Throws<InputException>(()=>Validation.OperationKey(Guid.Empty));
    [Fact] public void KeyAccepted()=>Validation.OperationKey(Guid.NewGuid());
    [Fact] public void EmptyRequiredTextRejected()=>Assert.Throws<InputException>(()=>Validation.Text("  ",20,"title"));
    [Fact] public void OptionalNullAccepted()=>Validation.Text(null,20,"comment",false);
    [Fact] public void OverlongTextRejected()=>Assert.Throws<InputException>(()=>Validation.Text(new string('x',201),200,"title"));
    [Fact] public void ZeroStepRejected()=>Assert.Throws<InputException>(()=>Validation.Positive(0,"step"));
    [Fact] public void NonAsciiCodeRejected()=>Assert.Throws<InputException>(()=>Validation.Code("اختبار"));
    [Fact] public void PasswordByteLimit()=>Assert.Throws<InputException>(()=>Validation.Password(new string('ش',37)));
    [Fact] public void ShortPasswordRejected()=>Assert.Throws<InputException>(()=>Validation.Password("short"));
    [Fact] public void NullCharacterPasswordRejected()=>Assert.Throws<InputException>(()=>Validation.Password("0123456789ab\0"));
    [Fact] public void PasswordHashRoundTrip(){var p="Unit-Only!123456";var hash=AuthService.GeneratePasswordHash(p);Assert.True(BCrypt.Net.BCrypt.Verify(p,hash));Assert.False(BCrypt.Net.BCrypt.Verify(p+"x",hash));Assert.NotEqual(hash,AuthService.GeneratePasswordHash(p));}
    [Fact] public void SqlParameterTypes(){var p=SqlExecutor.Param("@ActorPublicID",SqlDbType.Char,9,"100000000");Assert.Equal(SqlDbType.Char,p.SqlDbType);Assert.Equal(9,p.Size);Assert.Equal("100000000",p.Value);var nullable=SqlExecutor.Param("@Comment",SqlDbType.NVarChar,1000,null);Assert.Equal(DBNull.Value,nullable.Value);Assert.Equal((byte)3,SqlExecutor.Param("@ExpiresAt",SqlDbType.DateTime2,0,DateTime.UtcNow).Scale);}
}
