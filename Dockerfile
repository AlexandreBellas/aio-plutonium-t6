FROM ubuntu:jammy

LABEL author="João Carlos Palma"


################################################################################
#                             Environment Variables                            #
################################################################################
ENV GAME_DIRECTORY="/t6server/T6"
ENV PLUTONIUM_DIRECTORY="/t6server/plutonium"
ENV IW4ADMIN_DIRECTORY="/t6server/admin"
ENV DOWNLOAD_DIRECTORY="/t6server/downloaded_files"
ENV STATUS_DIRECTORY="/t6server/status"

ENV WINEPREFIX="/root/.wine"
ENV WINEDEBUG="fixme-all"
ENV WINEARCH="win64"

ENV SERVER_KEY="YOUR_KEY_HERE"
ENV SERVER_PORT="4976"
ENV SERVER_MODE="Zombie"
ENV LAN_MODE="false"
ENV SERVER_MOD=""

ENV SERVER_MAX_CLIENTS=""
ENV SERVER_RCON_PASSWORD="admin"
ENV SERVER_MAP_ROTATION=""
ENV SERVER_PASSWORD=""
ENV SERVER_LOG=""
ENV SLIM_GAME_FILES="false"

ENV ADMIN_PORT="1624"

################################################################################
#                            Container Provisioning                            #
################################################################################

# Create needed directories
RUN mkdir -p $GAME_DIRECTORY \
			 $PLUTONIUM_DIRECTORY \
			 $IW4ADMIN_DIRECTORY \
			 $DOWNLOAD_DIRECTORY \
			 $STATUS_DIRECTORY

# Packages. IW4MAdmin needs ASP.NET Core 10, which jammy only ships from the backports PPA.
# https://plutonium.pw/docs/server/t6/setting-up-a-server/ still says ".NET 6 or newer".
RUN apt-get update && apt-get install -y \
	wget \
	curl \
	zip \
	unzip \
	screen \
	ca-certificates \
	gnupg2 \
	software-properties-common \
	xvfb \
	aria2 \
	apt-transport-https \
	avahi-daemon \
	avahi-utils \
	&& add-apt-repository -y ppa:dotnet/backports \
	&& apt-get update \
	&& apt-get install -y aspnetcore-runtime-10.0 \
	&& apt-get upgrade -y \
	&& rm -rf /var/lib/apt/lists/*


################################################################################
#                               Installing WINE                                #
################################################################################

COPY resources/install_wine.sh /t6server/install_wine.sh 
RUN chmod +x /t6server/install_wine.sh 
# [TODO] Run installer of the script in the server-launch.sh
RUN bash /t6server/install_wine.sh  && rm /t6server/install_wine.sh 


################################################################################
#                             Installing Updater                               #
################################################################################

COPY resources/check_updater.sh /t6server/check_updater.sh
#Make sure the script is executable by anyone
RUN chmod ugo+x /t6server/check_updater.sh


# Prepare server launch
WORKDIR /t6server
COPY resources/server-launch.sh .
RUN chmod +x server-launch.sh

CMD ["./server-launch.sh"]
