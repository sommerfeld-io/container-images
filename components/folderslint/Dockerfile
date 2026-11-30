FROM dhi.io/node:26.13.1-debian13-dev AS build

RUN npm install --location=global --prefix=/usr/local folderslint@1.2.0


FROM dhi.io/node:26.13.1-debian13
LABEL maintainer="sebastian@sommerfeld.io"

COPY --from=build /usr/local/lib/node_modules/folderslint /usr/local/lib/node_modules/folderslint

ENTRYPOINT [ "node", "/usr/local/lib/node_modules/folderslint/index.js" ]
