namespace ApprovalFlow.API.Security;
public sealed class JwtSettings
{
    public string Issuer {get;init;}="ApprovalFlow";
    public string Audience {get;init;}="ApprovalFlow.API";
    public string SigningKey {get;init;}="";
    public byte[] GetKey()
    {
        byte[] key;
        try {key=Convert.FromBase64String(SigningKey);} catch(FormatException){throw new InvalidOperationException("Jwt:SigningKey must be a base64-encoded random key.");}
        if(key.Length<32||string.IsNullOrWhiteSpace(Issuer)||string.IsNullOrWhiteSpace(Audience))throw new InvalidOperationException("JWT configuration requires a random key of at least 32 bytes, issuer and audience.");
        return key;
    }
}
