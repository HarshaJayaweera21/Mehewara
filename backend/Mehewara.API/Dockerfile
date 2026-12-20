FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src

COPY backend/Mehewara.API/Mehewara.API.csproj backend/Mehewara.API/
RUN dotnet restore backend/Mehewara.API/Mehewara.API.csproj

COPY backend/Mehewara.API/ backend/Mehewara.API/
RUN dotnet publish backend/Mehewara.API/Mehewara.API.csproj \
    --configuration Release \
    --output /app/publish \
    --no-restore

# EF Core migration bundle, run as a one-off ECS task before the API starts (docker build --target migrations)
FROM build AS migrations-build
RUN dotnet tool install --global dotnet-ef --version 8.* \
 && /root/.dotnet/tools/dotnet-ef migrations bundle \
    --project backend/Mehewara.API/Mehewara.API.csproj \
    --self-contained -r linux-x64 -o /efbundle

FROM mcr.microsoft.com/dotnet/runtime-deps:8.0 AS migrations
COPY --from=migrations-build /efbundle /efbundle
ENTRYPOINT ["/bin/sh", "-c", "/efbundle --connection \"$ConnectionStrings__DefaultConnection\""]

FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS runtime
WORKDIR /app
ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080

COPY --from=build /app/publish .
ENTRYPOINT ["dotnet", "Mehewara.API.dll"]
