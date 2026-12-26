# ---- Stage 1: build the API with the full .NET SDK ----
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
# Copy only the project file first, so the (slow) package restore is cached
# and only repeats when the packages change.
COPY backend/SocietyConnect.Api/SocietyConnect.Api.csproj backend/SocietyConnect.Api/
RUN dotnet restore backend/SocietyConnect.Api
COPY backend/ backend/
RUN dotnet publish backend/SocietyConnect.Api -c Release -o /app --no-restore

# ---- Stage 2: a small runtime image, no compilers or SDK ----
FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080
# A folder for the login-token keys that the compose file mounts as a volume.
RUN mkdir -p /keys && chown $APP_UID /keys
# Do not run as root inside the container.
USER $APP_UID
ENTRYPOINT ["dotnet", "SocietyConnect.Api.dll"]
