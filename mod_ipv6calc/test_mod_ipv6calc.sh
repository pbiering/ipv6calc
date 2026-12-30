#!/usr/bin/env bash
#
# Project    : ipv6calc
# File       : test_mod_ipv6calc.sh
# Copyright  : 2015-2026 by Peter Bieringer <pb (at) bieringer.de>
#
# Test patterns for ipv6calc conversions

if file .libs/mod_ipv6calc.so | grep -q -w 32-bit; then
	# module compiled for 32-bit
	if file -L /usr/sbin/httpd | grep -q -w 64-bit; then
		# httpd is 64-bit
		echo "NOTICE: can't execute test as module was compiled for 32-bit but server is 64-bit"
		exit 0
	fi
fi

for BIN_PS in /bin/ps /usr/bin/ps; do
	if [ -x "$BIN_PS" ]; then
		break
	fi
done

for BIN_IP in /sbin/ip /usr/sbin/ip; do
	if [ -x "$BIN_IP" ]; then
		break
	fi
done

port=8080


create_apache_root_and_start() {
	echo "INFO  : create temporary base directory"
	dir_base=$(mktemp -d /tmp/mod_ipv6calc.XXXXX)
	if [ -z "$dir_base" ]; then
		echo "ERROR : can't create temporary directory"
		return 1
	fi
	echo "INFO  : temporary base directory created: $dir_base"

	for dir in $dir_base/conf $dir_base/var $dir_base/modules $dir_base/logs $dir_base/conf.d $dir_base/conf.modules.d $dir_base/conf/extra $dir_base/var/www $dir_base/var/www/cgi-bin $dir_base/var/www/html $dir_base/var/www/ipv6calc $dir_base/var/www/ipv6calc/cgi-bin $dir_base/run; do
		echo "INFO  : create directory: $dir"
		mkdir $dir
		if [ $? -ne 0 ]; then
			echo "ERROR : can't create directory: $dir"
			return 1
		fi
		echo "INFO  : directory created: $dir"
	done

	# store dummy index.html
	echo "INFO  : create index.html: $dir_base/var/www/html/index.html"
	cat <<END >$dir_base/var/www/html/index.html
<html>
<head>ipv6calc test</head>
<body>ipc6calc test</body>
</html>
END
	if [ $? -ne 0 ]; then
		echo "ERROR : can't create index.html: $dir_base/var/www/html/index.html"
		return 1
	fi

	# copy cgi
	cp ipv6calc.cgi $dir_base/var/www/ipv6calc/cgi-bin
	if [ $? -ne 0 ]; then
		echo "ERROR : can't copy ipv6calc.cgi to $dir_base/var/www/ipv6calc/cgi-bin"
		return 1
	fi

	for file in /etc/httpd/conf/httpd.conf /etc/httpd/conf/magic; do
		echo "INFO  : copy file: $file -> $dir_base/conf"
		cp -p $file $dir_base/conf/
		if [ $? -ne 0 ]; then
			echo "ERROR : can't copy file: $file"
			return 1
		fi
		echo "INFO  : file copied: $file -> $dir_base/conf"
	done

	echo "INFO  : define listen port $port in $dir_base/conf/httpd.conf"
	perl -pi -e "s/^Listen.*/Listen $port/g" $dir_base/conf/httpd.conf
	if [ $? -ne 0 ]; then
		echo "ERROR : can't define listen port: $dir_base/conf/httpd.conf"
		return 1
	fi

	echo "INFO  : change log level to debug $dir_base/conf/httpd.conf"
	perl -pi -e 's/^LogLevel .*/LogLevel debug/g' $dir_base/conf/httpd.conf
	if [ $? -ne 0 ]; then
		echo "ERROR : can't define LogLevel: $dir_base/conf/httpd.conf"
		return 1
	fi

	echo "INFO  : extend /var in $dir_base/conf/httpd.conf"
	perl -pi -e "s|/var|$dir_base/var|g" $dir_base/conf/httpd.conf
	if [ $? -ne 0 ]; then
		echo "ERROR : can't extend /var in: $dir_base/conf/httpd.conf"
		return 1
	fi

	echo "INFO  : specify pid file in $dir_base/conf/httpd.conf"
	echo "PidFile $dir_base/var/httpd.pid" >>$dir_base/conf/httpd.conf
	if [ $? -ne 0 ]; then
		echo "ERROR : can't specify pid file: $dir_base/conf/httpd.conf"
		return 1
	fi

	perl -pi -e 's/^ServerRoot.*$//g' $dir_base/conf/httpd.conf

	# Fedora/EL
	echo "INFO  : copy files for Fedora/EL"
	for file in 00-base.conf 00-mpm.conf 00-systemd.conf 01-cgi.conf; do
		if [ -e /etc/httpd/conf.modules.d/$file ]; then
			echo "INFO  : copy file: $file"
			cp /etc/httpd/conf.modules.d/$file $dir_base/conf.modules.d/
		else
			echo "WARN  : skip copy file: $file (not found)"
		fi
	done

	# ArchLinux/Gentoo
	echo "INFO  : copy files for ArchLinux/Gentoo"
	for file in httpd-mpm.conf httpd-multilang-errordoc.conf httpd-autoindex.conf httpd-languages.conf httpd-userdir.conf httpd-default.conf; do
		if [ -e /etc/httpd/conf/extra/$file ]; then
			echo "INFO  : copy file: $file"
			cp /etc/httpd/conf/extra/$file $dir_base/conf/extra/
		else
			echo "WARN  : skip copy file: $file (not found)"
		fi
	done
	for file in mime.types; do
		if [ -e /etc/httpd/conf/$file ]; then
			echo "INFO  : copy file: $file"
			cp /etc/httpd/conf/$file $dir_base/conf/
		else
			echo "WARN  : skip copy file: $file (not found)"
		fi
	done

	# disable auth modules
	if [ -e $dir_base/conf.modules.d/00-base.conf ]; then
		perl -pi -e 's/^LoadModule authn.*$//g' $dir_base/conf.modules.d/00-base.conf
		perl -pi -e 's/^LoadModule authn.*$//g' $dir_base/conf.modules.d/00-base.conf
		perl -pi -e 's/^LoadModule auth_digest_module.*$//g' $dir_base/conf.modules.d/00-base.conf
	fi

	cp /etc/httpd/modules/* $dir_base/modules/
	# copy mod_ipv6calc
	cp .libs/mod_ipv6calc.so $dir_base/modules/
	cp ipv6calc.conf $dir_base/conf.d/

	## adjust ipv6calc.conf settings	
	# load module
	perl -pi -e 's/#(LoadModule.*)/$1/g' $dir_base/conf.d/ipv6calc.conf

	# enable module
	perl -pi -e 's/#(ipv6calcEnable).*/$1 on/g' $dir_base/conf.d/ipv6calc.conf

	# enable anonymized access logging
	perl -pi -e 's/#(CustomLog.*)/$1/g' $dir_base/conf.d/ipv6calc.conf

	if [ "$debug_module" = "1" ]; then
		# enable module debugging
		perl -pi -e 's/#(ipv6calcDebuglevel.*-1)/$1/g' $dir_base/conf.d/ipv6calc.conf
	fi

	if [ "$debug_library" = "1" ]; then
		# enable library debugging
		perl -pi -e 's/#(ipv6calcOption\s+debug).*/$1 -1/g' $dir_base/conf.d/ipv6calc.conf
	fi

	echo "INFO  : extend /var in $dir_base/conf.d/ipv6calc.conf"
	perl -pi -e "s|/var|$dir_base/var|g" $dir_base/conf.d/ipv6calc.conf
	if [ $? -ne 0 ]; then
		echo "ERROR : can't extend /var in: $dir_base/conf.d/ipv6calc.conf"
		return 1
	fi

	## disable databases by option
	[ "$disable_geoip2" = "1" ]       && perl -pi -e 's/#(ipv6calcOption\s+db-geoip2-disable\s+yes)$/$1/g' $dir_base/conf.d/ipv6calc.conf
	[ "$disable_ip2location" = "1" ]  && perl -pi -e 's/#(ipv6calcOption\s+db-ip2location-disable\s+yes)$/$1/g' $dir_base/conf.d/ipv6calc.conf
	[ "$disable_ip2location2" = "1" ] && perl -pi -e 's/#(ipv6calcOption\s+db-ip2location2-disable\s+yes)$/$1/g' $dir_base/conf.d/ipv6calc.conf
	[ "$disable_dbip2" = "1" ]        && perl -pi -e 's/#(ipv6calcOption\s+db-dbip2-disable\s+yes)$/$1/g' $dir_base/conf.d/ipv6calc.conf
	[ "$disable_external" = "1" ]     && perl -pi -e 's/#(ipv6calcOption\s+db-external-disable\s+yes)$/$1/g' $dir_base/conf.d/ipv6calc.conf

	[ "$action_asn" = "0" ]    && perl -pi -e 's/(ipv6calcActionAsn\s+).*$/$1 off/g'         $dir_base/conf.d/ipv6calc.conf
	[ "$action_cc" = "0" ]     && perl -pi -e 's/(ipv6calcActionCountrycode\s+).*$/$1 off/g' $dir_base/conf.d/ipv6calc.conf
	[ "$action_reg" = "0" ]    && perl -pi -e 's/(ipv6calcActionRegistry\s+).*$/$1 off/g'    $dir_base/conf.d/ipv6calc.conf
	[ "$action_gid" = "0" ]    && perl -pi -e 's/(ipv6calcActionGeonameid\s+).*$/$1 off/g'   $dir_base/conf.d/ipv6calc.conf
	[ "$action_anon" = "0" ]   && perl -pi -e 's/(ipv6calcActionAnonymize\s+).*$/$1 off/g'   $dir_base/conf.d/ipv6calc.conf

	[ "$config_passive" = "1" ]   && perl -pi -e 's/(ipv6calcDefaultActive\s+).*$/$1 off/g'   $dir_base/conf.d/ipv6calc.conf
	[ "$config_passive" != "1" -a "$config_environment" = "1" ]   && echo "SetEnv ipv6calcPassive" >>$dir_base/conf.d/ipv6calc.conf
	[ "$config_passive" = "1" -a "$config_environment" = "1" ]   && echo "SetEnv ipv6calcActive" >>$dir_base/conf.d/ipv6calc.conf

	[ -n "$source_env_name" ]  && perl -pi -e "s/#(ipv6calcSourceEnvName\s+).*$/\$1 $source_env_name/g"   $dir_base/conf.d/ipv6calc.conf
	[ -n "$source_env_name" ]  && echo "SetEnvIf $source_env_name ^([0-9a-z:.,]+)$ $source_env_name=\$1" >>$dir_base/conf.d/ipv6calc.conf

	# ArchLinux / Gentoo
	echo "INFO  : adjustments for ArchLinux/Gentoo"
	perl -pi -e 's#/var/log/httpd#/logs#g' $dir_base/conf/httpd.conf
	perl -pi -e 's#conf/conf.d/#conf.d/#g' $dir_base/conf/httpd.conf

	echo "INFO  : start httpd with ServerRoot $dir_base and base config $dir_base/conf/httpd.conf"
	/usr/sbin/httpd -X -e info -d $dir_base &
	if [ $? -eq 0 ]; then
		httpd_pid=$!
		echo "INFO  : httpd started in background with pid=$httpd_pid"
		sleep 1
		if $BIN_PS -p $httpd_pid --no-headers >/dev/null 2>&1; then
                        echo "INFO  : httpd started in background (wait 10 seconds for pid file now)"
                else
                        echo "ERROR : httpd did not start in background (pid missing: $httpd_pid)"
                        return 1
                fi
	fi

	limit=10
	i=0
	while [ ! -f $dir_base/var/httpd.pid ]; do
		i=$[ $i + 1 ]
		if [ $i -gt 10 ]; then
			break
		fi
		sleep 1
	done

	pid="$(cat "$dir_base/var/httpd.pid")"

	if [ -z "$pid" ]; then
		echo "ERROR : httpd PID file empty: $dir_base/var/httpd.pid"
		return 1
	fi

	if ! $BIN_PS -p $pid --no-headers >/dev/null 2>&1; then
		echo "ERROR : httpd started with PID but no longer running: $pid"
		return 1
	fi

	echo "INFO  : httpd started with PID: $pid"

	if [ -f $dir_base/logs/error_log ]; then
		grep ipv6calc $dir_base/logs/error_log
		lines_error_log=$(cat "$dir_base/logs/error_log" | wc -l)
	fi

	
	if [ "$debug_lsof" = "1" ]; then
		echo "INFO  : list of open files of pid: $pid"
		lsof -p $pid
	fi

	if [ "$debug_config" = "1" ]; then
		echo "INFO  : list effective module config"
		grep -v "^\s*#" $dir_base/conf.d/ipv6calc.conf | grep -v "^\s*$"
	fi

	echo "NOTICE: base directory is     : $dir_base"
	echo "NOTICE: httpd conf is         : $dir_base/conf/httpd.conf"
	echo "NOTICE: ipv6calc module config: $dir_base/conf.d/ipv6calc.conf"
	echo "NOTICE: error log             : $dir_base/logs/error_log"
	echo "NOTICE: access log            : $dir_base/logs/access_log"
	echo "NOTICE: anonymized access log : $dir_base/logs/access_anon_log"
	echo "NOTICE: port                  : $port"
}

stop_apache() {
	if [ -z "$pid" -a -n "$dir_base" -a -f "$dir_base/var/httpd.pid" ]; then
		pid="$(cat "$dir_base/var/httpd.pid")"
	fi

	if [ -n "$pid" ]; then
		echo "NOTICE: kill started httpd with PID: $pid"
		kill $pid

		sleep 1
		if $BIN_PS -p $pid --no-headers; then
			echo "WARN  : process still running (kill now with -9)"
			kill -9 $pid
		fi
	else
		if ! $BIN_PS u -C httpd --no-headers | grep "/tmp/mod_ipv6calc"; then
			# nothing to do
			echo "INFO  : no related httpd process found to kill"
			return 0
		fi

		if [ ! -x /usr/bin/killall ]; then
			echo "ERROR : no httpd PID given, but no 'killall' available (provided by RPM: psmisc)"
			echo "ERROR : you have to kill process manually"
		else
			echo "WARN  : no httpd PID given, use killall"
			/usr/bin/killall httpd
		fi

		sleep 1
		if $BIN_PS u -C httpd --no-headers | grep "/tmp/mod_ipv6calc"; then
			echo "WARN  : process still running (kill now with -9)"
			/usr/bin/killall -9 httpd
		fi
	fi
}


exec_request() {
	dst="$1"
	expect="$2"
	cannotparse="$3"

	if [ -n "$repeat" ]; then
		max=$[ $repeat + 1 ]
	else
		max=1
	fi

	count=0

	while [ $count -lt $max ]; do
		# update number of lines
		lines_error_log=$(cat "$dir_base/logs/error_log" | wc -l)

		# curl-7.29.0-19.el7.x86_64 is broken, -g required
		echo "NOTICE: test: $1 count=$count"
		if [ -n "$source_env_value" -a -n "$source_env_name" ]; then
			source_header_name=${source_env_name}
			curl -v -g -H "$source_header_name: $source_env_value" "http://$1:$port/" >/dev/null
		else
			curl -v -g -s "http://$1:$port/" >/dev/null
		fi

		if [ $? -ne 0 ]; then
			echo "ERROR : curl request to $1:$port failed"
			return 1
		fi

		echo "INFO  : access log entry"
		tail -1 $dir_base/logs/access_log

		if [ -f "$dir_base/logs/access_anon_log" -a -s "$dir_base/logs/access_anon_log" ]; then
			echo "INFO  : anonymized access log entry"
			log_anon=$(tail -1 $dir_base/logs/access_anon_log)
			echo "$log_anon"
			if [ "$config_passive" = "1" -a "$config_environment" != "1" ]; then
				if echo "$log_anon" | grep -q "PbD"; then
					echo "INFO  : anonymized access log entry is containing 'PdD' (OK)"
				else
					echo "ERROR : anonymized access log entry is not containing 'PdD'"
					return 1
				fi
			elif [ "$config_passive" != "1" -a "$config_environment" = "1" ]; then
				if echo "$log_anon" | grep -q "PbE"; then
					echo "INFO  : anonymized access log entry is containing 'PbE' (OK)"
				else
					echo "ERROR : anonymized access log entry is not containing 'PbE'"
					return 1
				fi
			fi
		else
			echo "ERROR : anonymized access log missing or empty"
			return 1
		fi

		echo "INFO  : error log entry from line: $[ $lines_error_log + 1 ]"
		tail -n +$[ $lines_error_log + 1 ] "$dir_base/logs/error_log" | grep "ipv6calc"

		result_parser=$(tail -n +$[ $lines_error_log + 1 ] "$dir_base/logs/error_log" | grep "cannot parse client IP address" | tail -1 | awk '{ print $NF }')
		if [ -n "$result_parser" ]; then
			if [ -n "$cannotparse" ]; then
				echo "INFO  : cannot parse: $result_parser (expected)"
			else
				echo "ERROR : cannot parse: $result_parser (NOT expected)"
				return 1
			fi
		fi

		result=$(tail -n +$[ $lines_error_log + 1 ] "$dir_base/logs/error_log" | grep "client IP address anonymized" | tail -1 | awk '{ print $NF }')
		if [ -n "$expect" ]; then
			if [ "$expect" == "$result" ]; then
				echo "INFO  : extracted anonymized IP: $result (matching expected value)"
				return 0
			else
				echo "ERROR : extracted anonymized IP: $result (NOT matching expected value: $expect)"
				return 1
			fi
		else
			echo "INFO  : extracted anonymized IP: $result (no expected value provided)"
		fi

		count=$[ $count + 1 ]	
	done || return 1

	return 0
}


run_test_requests() {
	expect="$1"
	cannotparse="$2"
	echo "NOTICE: run test requests: expect=$expect cannotparse=$cannotparse address=$address source_env_value=$source_env_value"

	if [ -n "$address" ]; then
		if echo "$address" | grep -q ":"; then
			# IPv6
			exec_request "[$address]" "$expect" "$cannotparse"
		else
			# IPv4
			exec_request "$address" "$expect" "$cannotparse"
		fi
	else
		for ipv4 in $($BIN_IP -o addr show |grep -w inet | grep -w global | grep -vw deprecated | awk '{ print $4 }' | awk -F/ '{ print $1 }'); do
			exec_request "$ipv4" "$expect" "$cannotparse" || return 1
		done

		# retrieve local IPv6 address
		for ipv6 in $($BIN_IP -o addr show |grep -w inet6 | grep -w global | grep -vw deprecated | awk '{ print $4 }' | awk -F/ '{ print $1 }'); do
			exec_request "[$ipv6]" "$expect" "$cannotparse" || return 1
		done
	fi

	sleep 1

	return 0
}

#### Help
help() {
	cat <<END
$(basename "$0") [<options>] [-S|-K|-W]
	-S	start
	-K	stop (kill)
	-W	run workflow

	-m	enable debug module
	-l	enable debug library
	-f	list open files after start
	-c	show effective module config options

	-G	disable GeoIP(MMDB)
	-i	disable IP2Location(BIN)
	-M	disable IP2Location(MMDB)
	-D	disable db-ip.com(MMDB)
	-e	disable external databases

	-A	disable action ASN
	-C	disable action CountryCode
	-R	disable action Registry
	-I	disable action GeonameID
	-N	disable action Anonymization

	-P	disable 'ipv6calcDefaultActive'
	-E	keep 'ipv6calcDefaultActive', but set environment

	-s <name>	take client address from environment <name>

	-p <port>		(optional, default: $port)
	-b <base directory>	(optional)

	-a <address>	disable autoretrievement of local IP, use given one instead
	-r		repeat (1x)
END
}

#### Options
while getopts "z:MEPIDGrACRNca:fSKWb:mlgides:p:h\?" opt; do
	case $opt in
	    b)
		if [ -d "$OPTARG" ]; then
			dir_base=$OPTARG
		else
			echo "ERROR : given base directory doesn't exist: $dir_base"
		fi
		;;
	    m)
		debug_module=1
		;;
	    l)
		debug_library=1
		;;
	    f)
		debug_lsof=1
		;;
	    c)
		debug_config=1
		;;
	    g)
		echo "NOTICE: support removed for GeoIP(legacy): $opt"
		;;
	    G)
		disable_geoip2=1
		;;
	    i)
		disable_ip2location=1
		;;
	    M)
		disable_ip2location2=1
		;;
	    d)
		echo "NOTICE: support removed for db-ip.com(BerkeleyDB): $opt"
		;;
	    D)
		disable_dbip2=1
		;;
	    e)
		disable_external=1
		;;
	    S)
		action="start"
		;;
	    K)
		action="kill"
		;;
	    a)
		address="$OPTARG"
		;;
	    W)
		action="workflow"
		;;
	    A)
		action_asn="0"
		;;
	    C)
		action_cc="0"
		;;
	    R)
		action_reg="0"
		;;
	    I)
		action_gid="0"
		;;
	    N)
		action_anon="0"
		;;
	    P)
		config_passive="1"
		;;
	    p)
		port=$OPTARG
		;;
	    E)
		config_environment="1"
		;;
	    r)
		repeat=1
		;;
	    s)
		source_env_name=$OPTARG
		;;
	    z)
		source_env_value=$OPTARG
		;;
	    h|\?)
		help
		exit 1
		;;
	    *)
		echo "ERROR : unrecognized option: $opt"
		;;
	esac
done

case $action in
    workflow)
	#create_apache_root_and_start || exit 1
	#run_test_requests || exit 1
	#if [ $? -ne 0 ]; then stop_apache; exit 1; fi
	#stop_apache || exit 1

	# special tests using value from environment
	source_env_name="IPV6CALC_CLIENT_IP"
	address="127.0.0.1"
	debug_module=1 create_apache_root_and_start || exit 1

	source_env_value="fc00::1" run_test_requests "fc00::9:a929:4291:c02d:5d15"
	if [ $? -ne 0 ]; then stop_apache; exit 1; fi

	source_env_value="192.168.1.1" run_test_requests "192.168.1.0"
	if [ $? -ne 0 ]; then stop_apache; exit 1; fi

	# bad case
	source_env_value="abc.def" run_test_requests "" 1
	if [ $? -ne 0 ]; then stop_apache; exit 1; fi

	source_env_value="192.168.1.1,fc00::1" run_test_requests "" 1
	if [ $? -ne 0 ]; then stop_apache; exit 1; fi

	source_env_value="localhost" run_test_requests "" 1
	if [ $? -ne 0 ]; then stop_apache; exit 1; fi

	stop_apache || exit 1
	;;
    kill)
	stop_apache || exit 1
	;;
    start)
	create_apache_root_and_start || exit 1
	;;
    *)
	help
	exit 1
	;;
esac

